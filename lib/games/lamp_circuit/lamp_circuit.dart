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
  void toggle(int i) {
    for (final j in [i, i - 1, i + 1, i - columns, i + columns]) {
      if (j >= 0 && j < lights.length && distance(i, j) <= 1) {
        lights[j] = !lights[j];
      }
    }
  }

  @override
  void up(Offset p, Offset d) {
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
    (i) => lights[i] ? Colors.amber.shade500 : const Color(0xff24324b),
    label: (i) => lights[i] ? '☀' : '·',
    inset: 3,
  );
}
