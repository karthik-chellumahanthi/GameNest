import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/sudoku_models.dart';
import '../data/sudoku_level_data.dart';

class SudokuController extends ChangeNotifier {
  late SudokuBoard board;
  late SudokuLevel currentLevel;
  late SudokuPlayer player;

  int hearts = 3;
  int elapsedSeconds = 0;
  bool gameOver = false;
  bool levelComplete = false;
  Timer? gameTimer;

  // Number pad state
  int? selectedNumber;
  int? selectedRow;
  int? selectedCol;
  bool hintMode = false;
  String? hintError; // Error message for hint mode

  /// Initialize game
  void initGame({required String difficulty, int? startLevel}) {
    // Load level
    int levelNum = startLevel ?? 1;
    currentLevel = SudokuLevelData.getLevel(difficulty, levelNum);

    // Create board from puzzle
    board = _createBoardFromPuzzle(currentLevel.puzzle, currentLevel.solution);

    // Create player
    player = SudokuPlayer(currentLevel: levelNum, difficulty: difficulty);

    hearts = 3;
    elapsedSeconds = 0;
    gameOver = false;
    levelComplete = false;

    startTimer();
    notifyListeners();
  }

  /// Create board from puzzle and solution
  SudokuBoard _createBoardFromPuzzle(
    List<List<int>> puzzle,
    List<List<int>> solution,
  ) {
    final cells = List.generate(
      9,
      (i) => List.generate(
        9,
        (j) => SudokuCell(row: i, col: j, initialValue: puzzle[i][j]),
      ),
    );

    return SudokuBoard(cells: cells, solution: solution);
  }

  /// Start timer
  void startTimer() {
    gameTimer?.cancel();
    gameTimer = Timer.periodic(Duration(seconds: 1), (_) {
      elapsedSeconds++;
      notifyListeners();
    });
  }

  /// Stop timer
  void stopTimer() {
    gameTimer?.cancel();
  }

  /// Set cell value
  void setCellValue(int row, int col, int value) {
    if (gameOver || levelComplete) return;

    final cell = board.getCell(row, col);

    // Check if it's valid
    final isCorrect = value == board.solution[row][col];

    cell.setValue(value);

    if (value != 0 && !isCorrect) {
      // Wrong number entered
      hearts--;
      player.totalMistakes++;

      if (hearts <= 0) {
        gameOver = true;
        stopTimer();
      }
    }

    // Check if puzzle is solved
    if (board.isSolved()) {
      levelComplete = true;
      gameOver = true;
      stopTimer();
      player.score = _calculateScore();
      player.nextLevel();
      // Save progress to local storage
      saveProgress();
    }

    notifyListeners();
  }

  /// Clear cell
  void clearCell(int row, int col) {
    board.clearCell(row, col);
    notifyListeners();
  }

  /// Toggle hint mode - player needs to select a cell to reveal
  void toggleHintMode() {
    hintMode = !hintMode;
    if (!hintMode) {
      selectedRow = null;
      selectedCol = null;
      hintError = null;
    }
    notifyListeners();
  }

  /// Apply hint to the selected cell
  void applyHintToCell() {
    if (selectedRow != null && selectedCol != null && hintMode) {
      final cell = board.getCell(selectedRow!, selectedCol!);
      // Only give hint for empty cells
      if (cell.userValue == 0) {
        cell.setValue(board.solution[selectedRow!][selectedCol!]);
        hintError = null;
        hintMode = false;
        selectedRow = null;
        selectedCol = null;

        // Check if puzzle is solved after hint
        if (board.isSolved()) {
          levelComplete = true;
          gameOver = true;
          stopTimer();
          player.score = _calculateScore();
          player.nextLevel();
          // Save progress to local storage
          saveProgress();
        }
      } else {
        // Show error if user selected filled cell
        hintError = 'Select empty cell';
      }
      notifyListeners();
    }
  }

  /// Clear all user inputs
  void clearBoard() {
    board.reset();
    notifyListeners();
  }

  /// Get current puzzle cell value (for display)
  int getCellValue(int row, int col) {
    return board.getCell(row, col).userValue;
  }

  /// Get initial cell value
  int getInitialValue(int row, int col) {
    return board.getCell(row, col).initialValue;
  }

  /// Check if cell is initial
  bool isInitialCell(int row, int col) {
    return board.getCell(row, col).isInitial;
  }

  /// Get timer string
  String getTimerString() {
    final minutes = elapsedSeconds ~/ 60;
    final seconds = elapsedSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// Calculate score based on time and mistakes
  int _calculateScore() {
    int baseScore = 1000;
    int timeDeduction = (elapsedSeconds ~/ 10); // 1 point per 10 seconds
    int mistakeDeduction = player.totalMistakes * 50; // 50 points per mistake

    return (baseScore - timeDeduction - mistakeDeduction).clamp(0, 1000);
  }

  /// Restart current level
  void restartLevel() {
    initGame(difficulty: player.difficulty, startLevel: player.currentLevel);
  }

  /// Go to next level
  void nextLevel() {
    if (player.currentLevel < 100) {
      initGame(
        difficulty: player.difficulty,
        startLevel: player.currentLevel + 1,
      );
    }
  }

  /// Get difficulty
  String getDifficulty() {
    return player.difficulty;
  }

  /// Get current level
  int getCurrentLevel() {
    return player.currentLevel;
  }

  /// Select a number on the number pad
  void selectNumber(int number) {
    if (selectedNumber == number) {
      selectedNumber = null; // Deselect if clicking same number
    } else {
      selectedNumber = number;
      // If a cell is already selected, place the number immediately
      if (selectedRow != null && selectedCol != null) {
        setCellValue(selectedRow!, selectedCol!, number);
        selectedNumber = null;
        selectedRow = null;
        selectedCol = null;
      }
    }
    notifyListeners();
  }

  /// Select a cell
  void selectCell(int row, int col) {
    // If in hint mode, apply hint to selected cell
    if (hintMode) {
      selectedRow = row;
      selectedCol = col;
      applyHintToCell();
      return;
    }

    selectedRow = row;
    selectedCol = col;
    hintError = null;
    notifyListeners();
  }

  /// Place selected number in selected cell
  void placeNumber() {
    if (selectedNumber != null && selectedRow != null && selectedCol != null) {
      setCellValue(selectedRow!, selectedCol!, selectedNumber!);
      selectedNumber = null;
      notifyListeners();
    }
  }

  /// Clear selected cell
  void clearSelectedCell() {
    if (selectedRow != null && selectedCol != null) {
      setCellValue(selectedRow!, selectedCol!, 0);
      notifyListeners();
    }
  }

  /// Save current progress to local storage
  Future<void> saveProgress() async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'sudoku_current_level_${player.difficulty.toLowerCase()}';
    await prefs.setInt(key, player.currentLevel);
  }

  /// Load saved progress for a difficulty
  Future<int> loadSavedLevel(String difficulty) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'sudoku_current_level_${difficulty.toLowerCase()}';
    return prefs.getInt(key) ?? 1; // Default to level 1 if no saved progress
  }

  @override
  void dispose() {
    stopTimer();
    super.dispose();
  }
}
