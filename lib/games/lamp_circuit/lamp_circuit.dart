import 'package:flutter/material.dart';
import '../arcade/session.dart';

const lampCircuitSpec = GameSpec(
  'lamp_circuit',
  'Lamp Circuit',
  '💡',
  'Tap a lamp to switch it and its neighbours. Turn every light off.',
  {
    'Mode': ["3 × 3", "4 × 4", "5 × 5"],
  },
  LampCircuit.new,
);

class LampCircuit extends Session {
  LampCircuit(super.options, super.prefs) : super(id: 'lamp_circuit') {
    do {
      for (int i = 0; i < lights.length; i++) {
        if (random.nextBool()) toggle(i);
      }
    } while (!lights.contains(true));
  }
  @override
  int get columns => int.parse(mode[0]);
  late final lights = List.filled(columns * columns, false);
  int moves = 0;
  int? hintCell;
  // Each first-row choice forces the presses in all following rows.
  int? solutionMove() {
    final n = columns, mask = (1 << n) - 1;
    final rows = List.generate(n, (r) {
      int bits = 0;
      for (int c = 0; c < n; c++) {
        if (lights[r*n+c]) bits |= 1 << c;
      }
      return bits;
    });
    for (int first = 0; first <= mask; first++) {
      int previous = 0, press = first;
      int? candidate;
      for (int r = 0; r < n; r++) {
        if (press != 0) candidate ??= r*n + (press & -press).bitLength - 1;
        final next = (rows[r] ^ previous ^ press ^ (press << 1) ^ (press >> 1)) & mask;
        previous = press;
        press = next;
      }
      if (press == 0) return candidate;
    }
    return null;
  }

  @override
  List<(String, VoidCallback)> get actions => [('Hint', () => hintCell = solutionMove())];
  @override
  String get detail => hintCell == null ? '' : 'Tap the highlighted lamp.';
  void toggle(int i) {
    for (final j in [i, i - 1, i + 1, i - columns, i + columns]) {
      if (j >= 0 && j < lights.length && distance(i, j) <= 1) {
        lights[j] = !lights[j];
      }
    }
  }

  @override
  void up(Offset p, Offset d) {
    hintCell = null;
    toggle(cell(p));
    moves++;
    if (!lights.contains(true)) {
      record(moves, lowest: true);
      result = 'Circuit asleep!';
    }
  }

  @override
  String get status => '$moves moves   ·   Best ${best == 0 ? '—' : best}';
  @override
  void draw(Canvas c, Size s) => grid(
    c,
    s,
    (i) => hintCell == i ? Colors.pink : lights[i] ? Colors.amber.shade500 : const Color(0xff24324b),
    label: (i) => lights[i] ? '☀' : '·',
    inset: 3,
  );
}
