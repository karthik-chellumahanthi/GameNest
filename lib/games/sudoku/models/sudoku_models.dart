/// Sudoku cell model
class SudokuCell {
  final int row;
  final int col;
  final int initialValue; // 0 means empty
  int userValue; // User input
  Set<int> _marks = const {};
  Set<int> get marks => _marks;

  // An incorrect entry hides its notes until the player erases the entry.
  int get visibleDigit =>
      userValue == 0 && _marks.length == 1 ? _marks.single : userValue;
  bool showsDigit(int digit) =>
      userValue == 0 ? _marks.contains(digit) : userValue == digit;
  bool isInitial; // True if cell is pre-filled

  SudokuCell({required this.row, required this.col, required this.initialValue})
    : userValue = initialValue,
      isInitial = initialValue != 0;

  /// Reset cell to initial value
  void reset() {
    userValue = initialValue;
    _marks = const {};
  }

  /// Clear user input
  void clear() {
    setValue(0, preserveMarks: userValue != 0);
  }

  /// Tentative digits never participate in answer validation or scoring.
  void setMarks(Iterable<int> digits) {
    if (isInitial || userValue != 0) return;
    _marks = Set.unmodifiable(digits.where((d) => d >= 1 && d <= 9));
  }

  void toggleMark(int digit) {
    if (digit < 1 || digit > 9) return;
    final updated = {..._marks};
    if (!updated.add(digit)) updated.remove(digit);
    setMarks(updated);
  }

  void removeMark(int digit) {
    if (_marks.contains(digit)) {
      _marks = Set.unmodifiable(_marks.where((d) => d != digit));
    }
  }

  void setValue(int value, {bool preserveMarks = false}) {
    if (!isInitial && value >= 0 && value <= 9) {
      userValue = value;
      if (!preserveMarks) _marks = const {};
    }
  }

  /// Check if current value is valid in solution
  bool isCorrect(int solutionValue) {
    return userValue == solutionValue;
  }
}

/// Sudoku board model
class SudokuBoard {
  final List<List<SudokuCell>> cells;
  final List<List<int>> solution;

  SudokuBoard({required this.cells, required this.solution});

  /// Get cell at position
  SudokuCell getCell(int row, int col) {
    return cells[row][col];
  }

  bool isLocked(SudokuCell cell) =>
      cell.isInitial || cell.isCorrect(solution[cell.row][cell.col]);

  /// Indexed by keypad digit (1–9). Derive counts from the board so a hint,
  /// restart or restored game always gives the same result as manual entry.
  List<int> get remainingByDigit {
    final remaining = List<int>.filled(10, 0);
    for (final row in cells) {
      for (final cell in row) {
        final answer = solution[cell.row][cell.col];
        if (!cell.isCorrect(answer)) remaining[answer]++;
      }
    }
    return remaining;
  }

  bool canUseDigit(int digit) =>
      digit >= 1 && digit <= 9 && remainingByDigit[digit] > 0;

  /// Each square sharing a row, column or box appears only once.
  Iterable<SudokuCell> peersOf(SudokuCell cell) sync* {
    for (final row in cells) {
      for (final other in row) {
        if (other == cell) continue;
        if (other.row == cell.row ||
            other.col == cell.col ||
            (other.row ~/ 3 == cell.row ~/ 3 &&
                other.col ~/ 3 == cell.col ~/ 3)) {
          yield other;
        }
      }
    }
  }

  /// Only clues, hints and correct answers rule out a digit for this square.
  Iterable<SudokuCell> confirmedPeersOf(SudokuCell cell) =>
      peersOf(cell).where(isLocked);

  /// Only confirmed answers rule out candidates elsewhere.
  void setCellValue(int row, int col, int value) {
    final cell = cells[row][col];
    if (isLocked(cell)) return;
    if (value == 0) {
      cell.clear();
      return;
    }
    final correct = value == solution[row][col];
    cell.setValue(value, preserveMarks: !correct);
    if (correct) {
      for (final peer in peersOf(cell)) {
        peer.removeMark(value);
      }
    }
  }

  /// Clear cell
  void clearCell(int row, int col) {
    setCellValue(row, col, 0);
  }

  /// Check if all cells are filled
  bool isBoardFull() {
    for (int i = 0; i < 9; i++) {
      for (int j = 0; j < 9; j++) {
        if (cells[i][j].userValue == 0) {
          return false;
        }
      }
    }
    return true;
  }

  /// Check if board is solved correctly
  bool isSolved() {
    if (!isBoardFull()) return false;
    for (int i = 0; i < 9; i++) {
      for (int j = 0; j < 9; j++) {
        if (cells[i][j].userValue != solution[i][j]) {
          return false;
        }
      }
    }
    return true;
  }

  /// Get all mistakes (wrong values)
  int countMistakes() {
    int mistakes = 0;
    for (int i = 0; i < 9; i++) {
      for (int j = 0; j < 9; j++) {
        if (cells[i][j].userValue != 0 &&
            cells[i][j].userValue != solution[i][j]) {
          mistakes++;
        }
      }
    }
    return mistakes;
  }

  /// Reset board to initial state
  void reset() {
    for (int i = 0; i < 9; i++) {
      for (int j = 0; j < 9; j++) {
        cells[i][j].reset();
      }
    }
  }
}

/// Sudoku level model
class SudokuLevel {
  final int levelNumber; // 1-100
  final String difficulty; // 'Easy', 'Medium', 'Hard', 'Extreme'
  final List<List<int>> puzzle; // 9x9 puzzle
  final List<List<int>> solution; // 9x9 solution

  SudokuLevel({
    required this.levelNumber,
    required this.difficulty,
    required this.puzzle,
    required this.solution,
  });
}

/// Sudoku game player model
class SudokuPlayer {
  int currentLevel; // 1-100
  String difficulty; // 'Easy', 'Medium', 'Hard', 'Extreme'
  int score;
  int totalMistakes;

  SudokuPlayer({
    required this.currentLevel,
    required this.difficulty,
    this.score = 0,
    this.totalMistakes = 0,
  });

  /// Move to next level
  void nextLevel() {
    if (currentLevel < 100) {
      currentLevel++;
    }
  }

  /// Reset to level 1
  void resetLevel() {
    currentLevel = 1;
    score = 0;
    totalMistakes = 0;
  }
}
