// Run from the project root with `dart tool/generate_sudoku_extreme.dart`.
// Stage the catalog in build/ so re-running this offline search never
// silently replaces a published puzzle that a saved round depends on.
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'sudoku_grader.dart';

late Random _random;
final _count = List.generate(512, (mask) {
  var n = 0;
  for (; mask != 0; mask &= mask - 1) {
    n++;
  }
  return n;
});

// Backtracking is used only to create a solved grid and reject ambiguous
// clue removals. The grader must solve the final puzzle independently.
class _Grid {
  final cells = List.filled(81, 0);
  final rows = List.filled(9, 0);
  final cols = List.filled(9, 0);
  final boxes = List.filled(9, 0);

  int _box(int i) => i ~/ 27 * 3 + i % 9 ~/ 3;
  void _toggle(int i, int bit) {
    rows[i ~/ 9] ^= bit;
    cols[i % 9] ^= bit;
    boxes[_box(i)] ^= bit;
    cells[i] = cells[i] == 0 ? bit.bitLength : 0;
  }

  int _available(int i) => 511 & ~(rows[i ~/ 9] | cols[i % 9] | boxes[_box(i)]);

  bool _solve({bool generate = false}) {
    var cell = -1, candidates = 0, min = 10;
    for (var i = 0; i < 81; i++) {
      if (cells[i] != 0) continue;
      final mask = _available(i);
      final n = _count[mask];
      if (n == 0) return false;
      if (n < min) {
        cell = i;
        candidates = mask;
        min = n;
        if (min == 1) break;
      }
    }
    if (cell == -1) return true;
    while (candidates != 0) {
      var bits = candidates;
      if (generate) {
        for (var n = _random.nextInt(_count[bits]); n > 0; n--) {
          bits &= bits - 1;
        }
      }
      final bit = bits & -bits;
      _toggle(cell, bit);
      final solved = _solve(generate: generate);
      if (solved && generate) return true;
      _toggle(cell, bit);
      if (solved) return true;
      candidates ^= bit;
    }
    return false;
  }

  bool remove(int i) {
    final bit = 1 << (cells[i] - 1);
    _toggle(i, bit);
    // The previous puzzle was unique. Any second solution must differ here.
    for (var m = _available(i) & ~bit; m != 0; m &= m - 1) {
      _toggle(i, m & -m);
      final ambiguous = _solve();
      _toggle(i, m & -m);
      if (ambiguous) {
        _toggle(i, bit);
        return false;
      }
    }
    return true;
  }
}

typedef _Candidate = ({String puzzle, String solution, int moves});

// Swap clues to look for longer logical paths on the same solved grid.
// Keep only one puzzle per grid, even when multiple variants qualify.
_Candidate _improve(List<int> puzzle, List<int> solution, int moves) {
  final given = [
    for (var i = 0; i < 81; i++)
      if (puzzle[i] != 0) i,
  ];
  final empty = [
    for (var i = 0; i < 81; i++)
      if (puzzle[i] == 0) i,
  ];
  // Spend more effort on promising grids. Stop even if no better swap exists.
  for (var i = 0; moves < 10 && i < (500 << min(4, moves - 3)); i++) {
    final a = _random.nextInt(given.length), b = _random.nextInt(empty.length);
    final old = given[a], next = empty[b];
    puzzle[old] = 0;
    puzzle[next] = solution[next];
    final grade = gradeSudoku(puzzle);
    if (grade.solution != null && grade.steps.length >= moves) {
      moves = grade.steps.length;
      given[a] = next;
      empty[b] = old;
    } else {
      puzzle[old] = solution[old];
      puzzle[next] = 0;
    }
  }
  return (puzzle: puzzle.join(), solution: solution.join(), moves: moves);
}

List<_Candidate> _batch(int seed) {
  _random = Random(seed);
  final results = <_Candidate>[];
  for (var attempt = 0; attempt < 1000; attempt++) {
    final grid = _Grid().._solve(generate: true);
    final solution = [...grid.cells];
    final order = List.generate(81, (i) => i)..shuffle(_random);
    var clues = 81;
    var moves = 0;
    List<int>? best;
    for (final cell in order) {
      if (!grid.remove(cell)) continue;
      if (--clues > 24) continue;
      final grade = gradeSudoku(grid.cells);
      if (grade.solution != null && grade.steps.length >= moves) {
        moves = grade.steps.length;
        best = [...grid.cells];
      }
      if (clues == 22) break;
    }
    if (best == null || moves < 2) continue;
    results.add(
      moves < 3
          ? (puzzle: best.join(), solution: solution.join(), moves: moves)
          : _improve(best, solution, moves),
    );
  }
  return results;
}

Future<void> main() async {
  final start = Stopwatch()..start();
  final groups = List.generate(4, (_) => <_Candidate>[]);
  final histogram = <int, int>{};
  for (var batch = 0; batch < 150; batch++) {
    final results = await Future.wait([
      for (var i = 0; i < 4; i++)
        Isolate.run(() => _batch(370119 + batch * 4 + i)),
    ]);
    for (final candidate in results.expand((r) => r)) {
      final n = candidate.moves;
      histogram[n] = (histogram[n] ?? 0) + 1;
      final group = groups[min(3, n ~/ 2 - 1)];
      // Keep both step counts well represented within each of the first
      // three bands, rather than filling them with the easier count.
      if (group.length < 25 &&
          (n >= 8 || group.where((p) => p.moves == n).length < 13)) {
        group.add(candidate);
      }
    }
    stdout.writeln('${(batch + 1) * 4000} ${start.elapsed} $histogram');
    if (groups.every((group) => group.length == 25)) break;
  }
  if (groups.any((group) => group.length < 25)) {
    throw StateError('Not enough puzzles in all four difficulty bands.');
  }
  final output = StringBuffer()
    ..writeln(
      '// Generated by tool/generate_sudoku_extreme.dart. Keep level order stable for saves.',
    )
    ..writeln(
      '// Each record holds the starting grid (0 = empty) and its unique answer.',
    )
    ..writeln('const extremePuzzles = <(String, String)>[');
  for (final group in groups) {
    group.sort((a, b) {
      final byMoves = a.moves.compareTo(b.moves);
      return byMoves != 0 ? byMoves : a.puzzle.compareTo(b.puzzle);
    });
    for (final item in group) {
      output
        ..writeln('  (')
        ..writeln("    '${item.puzzle}',")
        ..writeln("    '${item.solution}',")
        ..writeln('  ),');
    }
  }
  output.writeln('];');
  Directory('build').createSync();
  File('build/extreme_puzzles.dart').writeAsStringSync(output.toString());
}
