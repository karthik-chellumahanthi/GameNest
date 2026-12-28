import 'dart:math';

import '../models/sudoku_models.dart';
import 'extreme_puzzles.dart';

/// Sudoku puzzle data repository with 100 levels per difficulty
class SudokuLevelData {
  static final _cache = <(String, int), SudokuLevel>{};

  static SudokuLevel getLevel(String difficulty, int levelNumber) {
    RangeError.checkValueInInterval(levelNumber, 1, 100, 'levelNumber');
    return _cache.putIfAbsent((difficulty, levelNumber), () {
      // These levels were graded offline. Never search for a sparse puzzle
      // on the UI thread, or change the seeds of the three existing modes.
      if (difficulty == 'Extreme') {
        final (puzzle, solution) = extremePuzzles[levelNumber - 1];
        return SudokuLevel(
          levelNumber: levelNumber,
          difficulty: difficulty,
          puzzle: _decode(puzzle),
          solution: _decode(solution),
        );
      }
      final (seed, solutionOffset, maskOffset, blanks) = switch (difficulty) {
        'Hard' => (99999, 20000, 200, 55),
        'Medium' => (54321, 10000, 100, 45),
        _ => (12345, 0, 0, 35),
      };
      final solution = _generateValidSudoku(
        levelNumber * seed + solutionOffset,
      );
      final random = Random(levelNumber * seed + maskOffset);
      // Retry a different removal order if this one runs out of removable clues.
      while (true) {
        final puzzle = [
          for (final row in solution) [...row],
        ];
        final order = List.generate(81, (i) => i)..shuffle(random);
        var removed = 0;
        for (final index in order) {
          final row = index ~/ 9, col = index % 9;
          puzzle[row][col] = 0;
          if (_solutions(puzzle) != 1) {
            puzzle[row][col] = solution[row][col];
          } else if (++removed == blanks) {
            return SudokuLevel(
              levelNumber: levelNumber,
              difficulty: difficulty,
              puzzle: puzzle,
              solution: solution,
            );
          }
        }
      }
    });
  }

  static List<List<int>> _decode(String grid) => [
    for (var start = 0; start < 81; start += 9)
      [for (var i = start; i < start + 9; i++) int.parse(grid[i])],
  ];

  // Search the most constrained cell first and stop at the second solution.
  static int _solutions(List<List<int>> board) {
    var bestMask = 0, bestRow = -1, bestCol = -1, fewest = 10;
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        if (board[r][c] != 0) continue;
        var mask = 0, count = 0;
        for (var d = 1; d <= 9; d++) {
          if (_isValidMove(board, r, c, d)) {
            mask |= 1 << d;
            count++;
          }
        }
        if (count == 0) return 0;
        if (count < fewest) {
          fewest = count;
          bestRow = r;
          bestCol = c;
          bestMask = mask;
          if (count == 1) break;
        }
      }
      if (fewest == 1) break;
    }
    if (bestRow == -1) return 1;
    var solutions = 0;
    for (var d = 1; d <= 9 && solutions < 2; d++) {
      if (bestMask & (1 << d) == 0) continue;
      board[bestRow][bestCol] = d;
      solutions += _solutions(board);
    }
    board[bestRow][bestCol] = 0;
    return solutions;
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
