import 'dart:math';
import '../models/sudoku_models.dart';

/// Sudoku puzzle data repository with 100 levels per difficulty
class SudokuLevelData {
  static final List<SudokuLevel> easyDifficultyLevels =
      _generateEasyDifficultyLevels();
  static final List<SudokuLevel> mediumDifficultyLevels =
      _generateMediumDifficultyLevels();
  static final List<SudokuLevel> hardDifficultyLevels =
      _generateHardDifficultyLevels();

  /// Get level by difficulty and level number
  static SudokuLevel getLevel(String difficulty, int levelNumber) {
    assert(
      levelNumber >= 1 && levelNumber <= 100,
      'Level must be between 1 and 100',
    );

    switch (difficulty) {
      case 'Easy':
        return easyDifficultyLevels[levelNumber - 1];
      case 'Medium':
        return mediumDifficultyLevels[levelNumber - 1];
      case 'Hard':
        return hardDifficultyLevels[levelNumber - 1];
      default:
        return easyDifficultyLevels[levelNumber - 1];
    }
  }

  /// Generate 100 easy difficulty Sudoku puzzles
  static List<SudokuLevel> _generateEasyDifficultyLevels() {
    return List.generate(100, (index) {
      final levelNum = index + 1;
      final seed = levelNum * 12345;
      return SudokuLevel(
        levelNumber: levelNum,
        difficulty: 'Easy',
        puzzle: _createEasySudokuPuzzle(seed),
        solution: _createEasySudokuSolution(seed),
      );
    });
  }

  /// Generate 100 medium difficulty Sudoku puzzles
  static List<SudokuLevel> _generateMediumDifficultyLevels() {
    return List.generate(100, (index) {
      final levelNum = index + 1;
      final seed = levelNum * 54321;
      return SudokuLevel(
        levelNumber: levelNum,
        difficulty: 'Medium',
        puzzle: _createMediumSudokuPuzzle(seed),
        solution: _createMediumSudokuSolution(seed),
      );
    });
  }

  /// Generate 100 hard difficulty Sudoku puzzles
  static List<SudokuLevel> _generateHardDifficultyLevels() {
    return List.generate(100, (index) {
      final levelNum = index + 1;
      final seed = levelNum * 99999;
      return SudokuLevel(
        levelNumber: levelNum,
        difficulty: 'Hard',
        puzzle: _createHardSudokuPuzzle(seed),
        solution: _createHardSudokuSolution(seed),
      );
    });
  }

  // Easy difficulty puzzles (35 empty cells)
  static List<List<int>> _createEasySudokuPuzzle(int seed) {
    final solution = _createEasySudokuSolution(seed);
    final puzzle = [
      for (var row in solution) [...row],
    ];

    // Remove exactly 35 cells strategically
    int removed = 0;
    const targetEmpty = 35;
    final positions = List.generate(81, (i) => i);
    _shuffleList(positions, seed);

    for (int idx in positions) {
      if (removed >= targetEmpty) break;
      final i = idx ~/ 9;
      final j = idx % 9;
      puzzle[i][j] = 0;
      removed++;
    }
    return puzzle;
  }

  static List<List<int>> _createEasySudokuSolution(int seed) {
    return _generateValidSudoku(seed);
  }

  // Medium difficulty puzzles (45 empty cells)
  static List<List<int>> _createMediumSudokuPuzzle(int seed) {
    final solution = _createMediumSudokuSolution(seed);
    final puzzle = [
      for (var row in solution) [...row],
    ];

    // Remove exactly 45 cells strategically
    int removed = 0;
    const targetEmpty = 45;
    final positions = List.generate(81, (i) => i);
    _shuffleList(positions, seed + 100);

    for (int idx in positions) {
      if (removed >= targetEmpty) break;
      final i = idx ~/ 9;
      final j = idx % 9;
      puzzle[i][j] = 0;
      removed++;
    }
    return puzzle;
  }

  static List<List<int>> _createMediumSudokuSolution(int seed) {
    return _generateValidSudoku(seed + 10000);
  }

  // Hard difficulty puzzles (55 empty cells)
  static List<List<int>> _createHardSudokuPuzzle(int seed) {
    final solution = _createHardSudokuSolution(seed);
    final puzzle = [
      for (var row in solution) [...row],
    ];

    // Remove exactly 55 cells strategically
    int removed = 0;
    const targetEmpty = 55;
    final positions = List.generate(81, (i) => i);
    _shuffleList(positions, seed + 200);

    for (int idx in positions) {
      if (removed >= targetEmpty) break;
      final i = idx ~/ 9;
      final j = idx % 9;
      puzzle[i][j] = 0;
      removed++;
    }
    return puzzle;
  }

  static List<List<int>> _createHardSudokuSolution(int seed) {
    return _generateValidSudoku(seed + 20000);
  }

  /// Generate a valid solved Sudoku using simple algorithm
  static List<List<int>> _generateValidSudoku(int seed) {
    final board = List.generate(9, (_) => List.filled(9, 0));
    _fillSudokuDiagonal(board, seed);
    _fillSudokuOther(board);
    return board;
  }

  /// Fill the diagonal 3x3 boxes (guaranteed no conflicts)
  static void _fillSudokuDiagonal(List<List<int>> board, int seed) {
    for (int box = 0; box < 3; box++) {
      final numbers = [1, 2, 3, 4, 5, 6, 7, 8, 9];
      _shuffleList(numbers, seed + box);

      for (int i = 0; i < 3; i++) {
        for (int j = 0; j < 3; j++) {
          final row = box * 3 + i;
          final col = box * 3 + j;
          board[row][col] = numbers[i * 3 + j];
        }
      }
    }
  }

  /// Fill remaining cells - returns true when complete
  static bool _fillSudokuOther(List<List<int>> board) {
    for (int i = 0; i < 9; i++) {
      for (int j = 0; j < 9; j++) {
        if (board[i][j] == 0) {
          for (int num = 1; num <= 9; num++) {
            if (_isValidMove(board, i, j, num)) {
              board[i][j] = num;
              if (_fillSudokuOther(board)) {
                return true;
              }
              board[i][j] = 0;
            }
          }
          return false;
        }
      }
    }
    return true; // All cells filled
  }

  /// Check if a number is valid at position
  static bool _isValidMove(List<List<int>> board, int row, int col, int num) {
    // Check row
    for (int j = 0; j < 9; j++) {
      if (board[row][j] == num) return false;
    }

    // Check column
    for (int i = 0; i < 9; i++) {
      if (board[i][col] == num) return false;
    }

    // Check 3x3 box
    final boxRow = (row ~/ 3) * 3;
    final boxCol = (col ~/ 3) * 3;
    for (int i = boxRow; i < boxRow + 3; i++) {
      for (int j = boxCol; j < boxCol + 3; j++) {
        if (board[i][j] == num) return false;
      }
    }

    return true;
  }

  /// Shuffle a list using proper Fisher-Yates algorithm with seed
  static void _shuffleList(List<int> list, int seed) {
    final random = Random(seed);
    for (int i = list.length - 1; i > 0; i--) {
      final j = random.nextInt(i + 1);
      final temp = list[i];
      list[i] = list[j];
      list[j] = temp;
    }
  }
}
