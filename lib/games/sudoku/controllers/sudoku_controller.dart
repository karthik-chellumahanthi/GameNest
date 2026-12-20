import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/sudoku_models.dart';
import '../data/sudoku_level_data.dart';

class SudokuController extends ChangeNotifier {
  late SudokuBoard board;
  late SudokuLevel currentLevel;
  late SudokuPlayer player;

  bool started = false;
  bool _paused = false;
  int hearts = 3;
  int elapsedSeconds = 0;
  bool gameOver = false;
  bool levelComplete = false;
  bool _usedContinue = false;
  bool get canContinueAfterGameOver =>
      gameOver && !levelComplete && hearts == 0 && !_usedContinue;

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;
    _usedContinue = true;
    hearts = 1;
    gameOver = false;
    startTimer();
    notifyListeners();
  }

  Timer? gameTimer;
  Future<void>? _pendingSave;

  // Number pad state
  int? selectedNumber;
  int? selectedRow;
  int? selectedCol;
  bool hintMode = false;
  String? hintError; // Error message for hint mode

  /// Initialize game
  void initGame({required String difficulty, int? startLevel}) {
    // Load level
    final levelNum = (startLevel ?? 1).clamp(1, 100);
    started = true;
    selectedNumber = selectedRow = selectedCol = null;
    hintMode = false;
    hintError = null;
    currentLevel = SudokuLevelData.getLevel(difficulty, levelNum);

    // Create board from puzzle
    board = _createBoardFromPuzzle(currentLevel.puzzle, currentLevel.solution);

    // Create player
    player = SudokuPlayer(currentLevel: levelNum, difficulty: difficulty);

    hearts = 3;
    _usedContinue = false;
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
    if (!started || gameOver || levelComplete || _paused) return;
    gameTimer = Timer.periodic(Duration(seconds: 1), (_) {
      elapsedSeconds++;
      notifyListeners();
    });
  }

  /// Stop timer
  void stopTimer() {
    gameTimer?.cancel();
  }

  void pause() {
    _paused = true;
    stopTimer();
  }

  void resume() {
    _paused = false;
    startTimer();
  }

  /// Set cell value
  void setCellValue(int row, int col, int value) {
    if (gameOver || levelComplete) return;

    final cell = board.getCell(row, col);

    if (cell.isInitial) return;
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

    _finishIfSolved();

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

        _finishIfSolved();
      } else {
        // Show error if user selected filled cell
        hintError = 'Select empty cell';
      }
      notifyListeners();
    }
  }

  void _finishIfSolved() {
    if (!board.isSolved()) return;
    gameOver = levelComplete = true;
    stopTimer();
    player.score = _calculateScore();
    _pendingSave = saveProgress();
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
    if (levelComplete && player.currentLevel < 100) {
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

    if (isInitialCell(row, col) || gameOver) return;
    if (selectedNumber != null) {
      setCellValue(row, col, selectedNumber!);
      selectedNumber = selectedRow = selectedCol = null;
    } else if (selectedRow == row && selectedCol == col) {
      selectedRow = selectedCol = null;
    } else {
      selectedRow = row;
      selectedCol = col;
    }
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
    final key = 'sudoku_current_level_${player.difficulty.toLowerCase()}';
    final next = (player.currentLevel + 1).clamp(1, 100);
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.get(key);
    if (saved is! int || saved < next || saved > 100) {
      await prefs.setInt(key, next);
    }
  }

  /// Load saved progress for a difficulty
  Future<int> loadSavedLevel(String difficulty) async {
    await _pendingSave;
    final prefs = await SharedPreferences.getInstance();
    final key = 'sudoku_current_level_${difficulty.toLowerCase()}';
    final saved = prefs.get(key);
    return saved is int ? saved.clamp(1, 100) : 1;
  }

  @override
  void dispose() {
    stopTimer();
    super.dispose();
  }
}
