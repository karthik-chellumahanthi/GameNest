/// Sudoku cell model
class SudokuCell {
  final int row;
  final int col;
  final int initialValue; // 0 means empty
  int userValue; // User input
  int _mark = 0;
  int get mark => _mark;
  int get visibleDigit => userValue == 0 ? mark : userValue;
  bool isInitial; // True if cell is pre-filled

  SudokuCell({required this.row, required this.col, required this.initialValue})
    : userValue = initialValue,
      isInitial = initialValue != 0;

  /// Reset cell to initial value
  void reset() {
    userValue = initialValue;
    _mark = 0;
  }

  /// Clear user input
  void clear() {
    setValue(0);
  }

  /// A tentative digit never participates in answer validation or scoring.
  void setMark(int digit) {
    if (!isInitial && userValue == 0 && digit >= 0 && digit <= 9) {
      _mark = digit;
    }
  }

  /// Set user value
  void setValue(int value) {
    if (!isInitial && value >= 0 && value <= 9) {
      userValue = value;
      _mark = 0;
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

  /// Set cell value
  void setCellValue(int row, int col, int value) {
    cells[row][col].setValue(value);
  }

  /// Clear cell
  void clearCell(int row, int col) {
    cells[row][col].clear();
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
