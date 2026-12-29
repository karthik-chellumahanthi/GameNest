import 'dart:async';
import 'dart:convert';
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
  SharedPreferences? _prefs;
  static String _slot(String difficulty) =>
      'sudoku_v1_${difficulty.toLowerCase()}';

  static int _unlocked(SharedPreferences prefs, String difficulty) {
    final value = prefs.get('sudoku_current_level_${difficulty.toLowerCase()}');
    return value is int ? value.clamp(1, 100) : 1;
  }

  static int? savedRoundLevel(SharedPreferences prefs, String difficulty) {
    final raw = prefs.get(_slot(difficulty));
    if (raw is! String) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final level = data['level'] as int;
      if (level >= 1 && level <= _unlocked(prefs, difficulty)) return level;
    } catch (_) {
      // An unreadable round must not affect unlocked levels.
    }
    return null;
  }

  void startOrResume(SharedPreferences prefs, String difficulty) {
    if (started) return;
    _prefs = prefs;
    final saved = savedRoundLevel(prefs, difficulty);
    if (saved != null) {
      try {
        final data =
            jsonDecode(prefs.getString(_slot(difficulty))!)
                as Map<String, dynamic>;
        final level = SudokuLevelData.getLevel(difficulty, saved);
        final cells = data['cells'] as String;
        final remaining = data['hearts'] as int;
        final mistakes = data['mistakes'] as int;
        final seconds = data['seconds'] as int;
        final continued = data['continued'] as bool;
        final hint = data['hint'] as bool;
        if (data['puzzle'] != level.puzzle.expand((row) => row).join() ||
            !RegExp(r'^[0-9]{81}$').hasMatch(cells) ||
            remaining < 1 ||
            remaining > 3 ||
            seconds < 0 ||
            (continued && remaining != 1) ||
            mistakes != (continued ? 3 : 3 - remaining)) {
          throw const FormatException('Invalid Sudoku round');
        }
        final restored = _createBoardFromPuzzle(level.puzzle, level.solution);
        // The original format used one character per cell, with 0 for no mark.
        final marks = data['marks'];
        for (var i = 0; i < 81; i++) {
          final cell = restored.getCell(i ~/ 9, i % 9);
          if (marks is String && marks.length == 81) {
            cell.setMarks([int.tryParse(marks[i]) ?? 0]);
          } else if (marks is List && marks.length == 81) {
            final notes = marks[i];
            if (notes is List && notes.length <= 9) {
              cell.setMarks(notes.whereType<int>());
            }
          }
          final savedValue = int.parse(cells[i]);
          cell.setValue(
            savedValue,
            preserveMarks: savedValue != level.solution[cell.row][cell.col],
          );
        }
        if (restored.isSolved()) throw const FormatException('Finished puzzle');
        currentLevel = level;
        board = restored;
        player = SudokuPlayer(
          currentLevel: saved,
          difficulty: difficulty,
          totalMistakes: mistakes,
        );
        started = true;
        hearts = remaining;
        elapsedSeconds = seconds;
        _usedContinue = continued;
        hintMode = hint;
        markMode = data['markMode'] == true;
        startTimer();
        notifyListeners();
        return;
      } catch (_) {
        prefs.remove(_slot(difficulty));
      }
    }
    initGame(difficulty: difficulty, startLevel: _unlocked(prefs, difficulty));
  }

  void _saveRound() {
    final prefs = _prefs;
    if (prefs == null || !started) return;
    final key = _slot(player.difficulty);
    if (gameOver) {
      prefs.remove(key);
      return;
    }
    prefs.setString(
      key,
      jsonEncode({
        'level': player.currentLevel,
        'puzzle': currentLevel.puzzle.expand((row) => row).join(),
        'cells': board.cells
            .expand((row) => row)
            .map((cell) => cell.userValue)
            .join(),
        'marks': [
          for (final cell in board.cells.expand((row) => row))
            cell.marks.toList(),
        ],
        'markMode': markMode,
        'seconds': elapsedSeconds,
        'hearts': hearts,
        'mistakes': player.totalMistakes,
        'continued': _usedContinue,
        'hint': hintMode,
      }),
    );
  }

  bool get canContinueAfterGameOver =>
      gameOver && !levelComplete && hearts == 0 && !_usedContinue;

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;
    _usedContinue = true;
    hearts = 1;
    gameOver = false;
    _saveRound();
    startTimer();
    notifyListeners();
  }

  Timer? gameTimer;
  Future<void>? _pendingSave;

  Timer? _conflictTimer;
  Set<SudokuCell> _markConflicts = const {};
  bool hasMarkConflict(SudokuCell cell) => _markConflicts.contains(cell);

  void _clearMarkConflicts() {
    _conflictTimer?.cancel();
    _conflictTimer = null;
    _markConflicts = const {};
  }

  bool _flashMarkConflicts(SudokuCell cell, int digit) {
    _markConflicts = board
        .confirmedPeersOf(cell)
        .where((peer) => peer.userValue == digit)
        .toSet();
    if (_markConflicts.isEmpty) return false;
    _conflictTimer = Timer(const Duration(milliseconds: 400), () {
      _clearMarkConflicts();
      notifyListeners();
    });
    return true;
  }

  /// A disabled key may explain a pencil conflict without editing the square.
  void explainBlockedMark(int digit) {
    final cell = selectedCell;
    if (!markMode || hintMode || gameOver || cell == null || !_canEnter(cell)) {
      return;
    }
    _clearMarkConflicts();
    _flashMarkConflicts(cell, digit);
    notifyListeners();
  }

  // Number pad state
  int? selectedNumber;
  int? selectedRow;
  int? selectedCol;
  bool markMode = false;
  bool hintMode = false;
  String? hintError; // Error message for hint mode

  SudokuCell? get selectedCell {
    final row = selectedRow, col = selectedCol;
    return row == null || col == null ? null : board.getCell(row, col);
  }

  // Locked squares can still be selected for highlighting in either mode.
  bool _canEnter(SudokuCell cell) =>
      !board.isLocked(cell) && (!markMode || cell.userValue == 0);

  /// Inspecting a locked clue still allows choosing a number for another cell.
  Set<int> get blockedDigits {
    final cell = selectedCell;
    if (cell == null || !_canEnter(cell)) return const {};
    return {for (final peer in board.confirmedPeersOf(cell)) peer.userValue};
  }

  /// Initialize game
  void initGame({required String difficulty, int? startLevel}) {
    _clearMarkConflicts();
    // Load level
    final levelNum = (startLevel ?? 1).clamp(1, 100);
    started = true;
    selectedNumber = selectedRow = selectedCol = null;
    markMode = false;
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

    _saveRound();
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
      if (elapsedSeconds % 5 == 0) _saveRound();
      notifyListeners();
    });
  }

  /// Stop timer
  void stopTimer() {
    gameTimer?.cancel();
  }

  void pause() {
    _paused = true;
    _clearMarkConflicts();
    stopTimer();
    _saveRound();
  }

  void resume() {
    _paused = false;
    startTimer();
  }

  void toggleMarkMode() {
    if (gameOver || levelComplete || hintMode) return;
    _clearMarkConflicts();
    markMode = !markMode;
    _saveRound();
    notifyListeners();
  }

  /// Both cell-first and number-first input use the current entry mode.
  void setCellValue(int row, int col, int value) {
    if (gameOver || levelComplete || hintMode) return;

    final cell = board.getCell(row, col);

    if (!_canEnter(cell) || (value != 0 && !board.canUseDigit(value))) return;
    _clearMarkConflicts();
    if (markMode) {
      if (value == 0) {
        cell.clear();
      } else if (!cell.marks.contains(value) &&
          _flashMarkConflicts(cell, value)) {
        notifyListeners();
        return;
      } else {
        cell.toggleMark(value);
      }
      _saveRound();
      notifyListeners();
      return;
    }

    // Check if it's valid
    final isCorrect = value == board.solution[row][col];

    board.setCellValue(row, col, value);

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
    _saveRound();
    notifyListeners();
  }

  /// Clear cell
  void clearCell(int row, int col) {
    _clearMarkConflicts();
    board.clearCell(row, col);
    _saveRound();
    notifyListeners();
  }

  /// Toggle hint mode - player needs to select a cell to reveal
  void toggleHintMode() {
    _clearMarkConflicts();
    hintMode = !hintMode;
    selectedNumber = selectedRow = selectedCol = null;
    hintError = null;
    _saveRound();
    notifyListeners();
  }

  /// Apply hint to the selected cell
  void applyHintToCell() {
    if (selectedRow != null && selectedCol != null && hintMode) {
      final cell = board.getCell(selectedRow!, selectedCol!);
      // Only give hint for empty cells
      if (cell.userValue == 0) {
        board.setCellValue(
          cell.row,
          cell.col,
          board.solution[cell.row][cell.col],
        );
        hintError = null;
        hintMode = false;
        selectedRow = null;
        selectedCol = null;

        _finishIfSolved();
        _saveRound();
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
    _clearMarkConflicts();
    board.reset();
    _saveRound();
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

  /// Leave a finished attempt without starting or saving a new puzzle.
  void returnToSetup() {
    if (!started || !gameOver) return;
    stopTimer();
    _clearMarkConflicts();
    started = gameOver = levelComplete = _paused = false;
    selectedNumber = selectedRow = selectedCol = null;
    hintError = null;
    markMode = hintMode = false;
    notifyListeners();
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

  /// Apply the same keypad restriction in both input orders. If the number
  /// came first, show the available keys for the tapped square on a conflict.
  void _enterFromKeypad(SudokuCell cell, int digit) {
    final numberFirst = selectedNumber != null;
    selectedNumber = null;
    if (!markMode &&
        board.confirmedPeersOf(cell).any((peer) => peer.userValue == digit)) {
      selectedRow = cell.row;
      selectedCol = cell.col;
      notifyListeners();
      return;
    }
    // Keep a square selected while toggling multiple pencil marks.
    if (!markMode || numberFirst) selectedRow = selectedCol = null;
    setCellValue(cell.row, cell.col, digit);
  }

  /// Select a number on the number pad
  void selectNumber(int number) {
    if (gameOver || hintMode || !board.canUseDigit(number)) return;
    final cell = selectedCell;
    if (cell != null && _canEnter(cell)) {
      _enterFromKeypad(cell, number);
      return;
    }
    selectedRow = selectedCol = null;
    selectedNumber = selectedNumber == number ? null : number;
    notifyListeners();
  }

  /// Select a cell
  void selectCell(int row, int col) {
    if (gameOver) return;
    // If in hint mode, apply hint to selected cell
    if (hintMode) {
      selectedRow = row;
      selectedCol = col;
      applyHintToCell();
      return;
    }

    hintError = null;
    final number = selectedNumber;
    final cell = board.getCell(row, col);
    if (number != null && _canEnter(cell)) {
      _enterFromKeypad(cell, number);
      return;
    }
    if (selectedRow == row && selectedCol == col) {
      selectedRow = selectedCol = null;
    } else {
      selectedRow = row;
      selectedCol = col;
    }
    notifyListeners();
  }

  /// Place selected number in selected cell
  void placeNumber() {
    final cell = selectedCell, number = selectedNumber;
    if (cell != null && number != null && _canEnter(cell)) {
      _enterFromKeypad(cell, number);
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
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final saved = prefs.get(key);
    if (saved is! int || saved < next || saved > 100) {
      await prefs.setInt(key, next);
    }
  }

  /// Load saved progress for a difficulty
  Future<int> loadSavedLevel(String difficulty) async {
    await _pendingSave;
    final prefs = await SharedPreferences.getInstance();
    return _unlocked(prefs, difficulty);
  }

  @override
  void dispose() {
    _clearMarkConflicts();
    stopTimer();
    _saveRound();
    super.dispose();
  }
}
