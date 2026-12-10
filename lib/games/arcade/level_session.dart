import 'package:flutter/material.dart';
import 'session.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class LevelSession extends Session {
  LevelSession(super.options, super.prefs, {required super.id}) {
    level = unlocked;
  }
  int get levelCount;
  static int highestUnlocked(SharedPreferences prefs, String id, int count) {
    final saved = prefs.getInt('${id}_unlocked') ?? 0;
    final oldFinal = id == 'bubble_blast' ? 9 : 14;
    // Older versions saved the final level's record without advancing the unlock.
    if (saved == oldFinal && prefs.containsKey('${id}_level_$oldFinal')) {
      return (oldFinal + 1).clamp(0, count - 1);
    }
    return saved.clamp(0, count - 1);
  }
  int get unlocked => highestUnlocked(prefs, id, levelCount);
  late int level;
  bool levelComplete = false;
  int moves = 0;
  @override
  String get recordKey => '${id}_level_$level';
  @override
  String get status =>
      'Level ${level + 1}/$levelCount   ·   $moves moves   ·   Best ${best == 0 ? '—' : best}';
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
    final advance = level == unlocked && level < levelCount - 1;
    record(moves, lowest: true);
    if (advance) {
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
