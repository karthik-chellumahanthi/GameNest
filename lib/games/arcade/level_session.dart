import 'package:flutter/material.dart';
import 'session.dart';

abstract class LevelSession extends Session {
  LevelSession(super.options, super.prefs, {required super.id}) {
    level = unlocked;
  }
  int get unlocked => (prefs.getInt('${id}_unlocked') ?? 0).clamp(0, 14);
  late int level;
  bool levelComplete = false;
  int moves = 0;
  @override
  String get recordKey => '${id}_level_$level';
  @override
  String get status =>
      'Level ${level + 1}/15   ·   $moves moves   ·   Best ${best == 0 ? '—' : best}';
  void reset();
  void select(int value) {
    level = value;
    moves = 0;
    levelComplete = false;
    result = '';
    reset();
  }

  void complete() {
    levelComplete = true;
    result = 'Level ${level + 1} complete!';
    record(moves, lowest: true);
    if (level == unlocked && level < 14) {
      prefs.setInt('${id}_unlocked', level + 1);
    }
  }

  @override
  List<(String, VoidCallback)> get actions => [
    if (level > 0) ('Previous', () => select(level - 1)),
    ('Restart', () => select(level)),
    if (level < unlocked) ('Next level', () => select(level + 1)),
  ];
  int? destination(int from, int dx, int dy) {
    final x = from % columns + dx, y = from ~/ columns + dy;
    if (x < 0 || x >= columns || y < 0 || y >= rows) return null;
    return y * columns + x;
  }
}
