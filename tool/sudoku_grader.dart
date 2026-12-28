// Development only. No search or answer key is used to grade a puzzle.
enum Technique { nakedPair, hiddenPair, nakedTriple, hiddenTriple, xWing }

typedef Grade = ({String? solution, List<Technique> steps});

final _units = [
  for (var r = 0; r < 9; r++) [for (var c = 0; c < 9; c++) r * 9 + c],
  for (var c = 0; c < 9; c++) [for (var r = 0; r < 9; r++) r * 9 + c],
  for (var b = 0; b < 9; b++)
    [for (var i = 0; i < 9; i++) b ~/ 3 * 27 + b % 3 * 3 + i ~/ 3 * 9 + i % 3],
];

final _peers = [
  for (var i = 0; i < 81; i++)
    ({
      ..._units[i ~/ 9],
      ..._units[9 + i % 9],
      ..._units[18 + _box(i)],
    }..remove(i)).toList(),
];

int _box(int i) => i ~/ 27 * 3 + i % 9 ~/ 3;
final _count = List.generate(512, (mask) {
  var n = 0;
  for (; mask != 0; mask &= mask - 1) {
    n++;
  }
  return n;
});

/// One step per productive pattern, always returning to simpler moves first.
/// A null solution means the selected techniques stalled.
Grade gradeSudoku(
  List<int> puzzle, {
  bool advanced = true,
  bool locked = true,
}) {
  final board = _Board(puzzle);
  final steps = <Technique>[];
  while (board.remaining > 0) {
    if (board.single()) continue;
    board.indexCandidates();
    if (board.hiddenSingle() || (locked && board.lockedCandidate())) continue;
    final move = advanced ? board.advancedMove() : null;
    if (move == null) return (solution: null, steps: steps);
    steps.add(move);
  }
  return (solution: board.values.join(), steps: steps);
}

class _Board {
  // Bit 0 maps to digit 1. Solved cells have no remaining candidates.
  final values = List.filled(81, 0);
  final masks = List.filled(81, 0x1ff);
  // For each unit and digit, store a mask of the positions it can occupy.
  final places = List.generate(27, (_) => List.filled(9, 0));
  int remaining = 81;

  _Board(List<int> puzzle) {
    for (var i = 0; i < 81; i++) {
      if (puzzle[i] != 0) _place(i, puzzle[i]);
    }
  }

  void _place(int cell, int digit) {
    final bit = 1 << (digit - 1);
    if (masks[cell] & bit == 0) throw StateError('Contradiction at $cell');
    values[cell] = digit;
    remaining--;
    masks[cell] = 0;
    for (final peer in _peers[cell]) {
      masks[peer] &= ~bit;
    }
  }

  bool single() {
    for (var cell = 0; cell < 81; cell++) {
      if (_count[masks[cell]] == 1) {
        _place(cell, masks[cell].bitLength);
        return true;
      }
    }
    return false;
  }

  void indexCandidates() {
    for (var u = 0; u < 27; u++) {
      final row = places[u]..fillRange(0, 9, 0);
      for (var p = 0; p < 9; p++) {
        for (var m = masks[_units[u][p]]; m != 0; m &= m - 1) {
          row[(m & -m).bitLength - 1] |= 1 << p;
        }
      }
    }
  }

  bool hiddenSingle() {
    for (var u = 0; u < 27; u++) {
      for (var d = 0; d < 9; d++) {
        final positions = places[u][d];
        if (_count[positions] == 1) {
          _place(_units[u][positions.bitLength - 1], d + 1);
          return true;
        }
      }
    }
    return false;
  }

  // Pointing and claiming. A digit confined to an intersection can be
  // removed from the rest of the intersecting row, column or box.
  bool lockedCandidate() {
    for (var u = 0; u < 27; u++) {
      for (var d = 0; d < 9; d++) {
        final p = places[u][d];
        if (p == 0 || _count[p] > 3) continue;
        final i = _units[u][p.bitLength - 1];
        final group = (p.bitLength - 1) ~/ 3;
        if (p & ~(7 << (group * 3)) == 0) {
          final other = u < 18 ? 18 + _box(i) : i ~/ 9;
          if (_excludeOutside(u, other, 1 << d)) return true;
        } else if (u >= 18 && p & ~(0x49 << ((p.bitLength - 1) % 3)) == 0) {
          if (_excludeOutside(u, 9 + i % 9, 1 << d)) return true;
        }
      }
    }
    return false;
  }

  bool _excludeOutside(int source, int target, int bit) {
    var changed = false;
    for (final cell in _units[target]) {
      if (masks[cell] & bit != 0 && !_units[source].contains(cell)) {
        masks[cell] &= ~bit;
        changed = true;
      }
    }
    return changed;
  }

  Technique? advancedMove() {
    for (final technique in Technique.values) {
      if (technique == Technique.xWing) {
        if (_xWing()) return technique;
        continue;
      }
      final hidden =
          technique == Technique.hiddenPair ||
          technique == Technique.hiddenTriple;
      final size =
          technique == Technique.nakedPair || technique == Technique.hiddenPair
          ? 2
          : 3;
      for (var u = 0; u < 27; u++) {
        final unit = _units[u];
        // Naked subsets group cells with the same pool of digits.
        // Hidden subsets reverse the roles of digits and cell positions.
        final sets = hidden ? places[u] : [for (final i in unit) masks[i]];
        for (var a = 0; a < 8; a++) {
          if (sets[a] == 0 || _count[sets[a]] > size) continue;
          for (var b = a + 1; b < 9; b++) {
            if (sets[b] == 0) continue;
            final union = sets[a] | sets[b];
            if (_count[union] > size) continue;
            final pair = (1 << a) | (1 << b);
            if (size == 2) {
              if (_restrict(unit, hidden, pair, union)) return technique;
            } else {
              for (var c = b + 1; c < 9; c++) {
                final triple = union | sets[c];
                if (sets[c] != 0 &&
                    _count[triple] == 3 &&
                    _restrict(unit, hidden, pair | (1 << c), triple)) {
                  return technique;
                }
              }
            }
          }
        }
      }
    }
    return null;
  }

  bool _restrict(List<int> unit, bool hidden, int selected, int union) {
    final affected = hidden ? union : ~selected;
    final keep = hidden ? selected : ~union;
    var changed = false;
    for (var p = 0; p < 9; p++) {
      final cell = unit[p];
      if (affected & (1 << p) != 0 && masks[cell] & ~keep != 0) {
        masks[cell] &= keep;
        changed = true;
      }
    }
    return changed;
  }

  // Two parallel lines have the same two positions for one digit.
  bool _xWing() {
    for (final base in [0, 9]) {
      for (var d = 0; d < 9; d++) {
        for (var a = base; a < base + 8; a++) {
          final pair = places[a][d];
          if (_count[pair] != 2) continue;
          for (var b = a + 1; b < base + 9; b++) {
            if (places[b][d] != pair) continue;
            var changed = false;
            for (var line = base; line < base + 9; line++) {
              if (line == a || line == b) continue;
              for (var p = pair & places[line][d]; p != 0; p &= p - 1) {
                masks[_units[line][p.bitLength - 1]] &= ~(1 << d);
                changed = true;
              }
            }
            if (changed) return true;
          }
        }
      }
    }
    return false;
  }
}
