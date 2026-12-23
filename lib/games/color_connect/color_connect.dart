import 'dart:convert';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const colorSpec = GameSpec(
  'color_connect',
  'Color Connect',
  '🌈',
  'Link matching endpoints and cover every square.',
  {
    'Mode': ['Beginner', 'Easy', 'Medium', 'Hard', 'Expert'],
    'Puzzle': ['Levels', 'Daily'],
    'Markers': ['Symbols', 'Colours'],
  },
  ColorConnect.new,
);

class ColorConnect extends Session with SavedRound {
  @override
  RoundData snapshot() => {'level': level, 'paths': paths, 'moves': moves};

  @override
  void restoreSnapshot(RoundData data) {
    final saved = data['paths'] as List;
    requireSave(data['level'] == level && saved.length == solution.length);
    final occupied = <int>{};
    for (int c = 0; c < saved.length; c++) {
      final path = savedInts(saved[c], max: rows * columns - 1);
      for (int i = 0; i < path.length; i++) {
        final owner = endpoint(path[i]);
        requireSave(occupied.add(path[i]) &&
            (i == 0 ? owner == c : distance(path[i - 1], path[i]) == 1 &&
                (owner < 0 || (owner == c && i == path.length - 1))));
      }
      paths[c] = path;
    }
    moves = savedInt(data['moves']);
  }

  ColorConnect(super.options, super.prefs) : super(id: 'color_connect') {
    load();
  }
  static late Map<String, dynamic> levels;
  @override
  int get columns => [
    5,
    6,
    7,
    9,
    12,
  ][['Beginner', 'Easy', 'Medium', 'Hard', 'Expert'].indexOf(mode)];
  String get levelKey => 'color_level_$mode';
  late int level;
  late List<List<int>> solution, paths;
  int active = -1, moves = 0;
  bool touched = false;
  void load() {
    final today = DateTime.now();
    level = options['Puzzle'] == 'Daily'
        ? DateTime.utc(
                today.year,
                today.month,
                today.day,
              ).millisecondsSinceEpoch ~/
              86400000 %
              60
        : (prefs.getInt(levelKey) ?? 0) % 60;
    solution = (levels['$columns'][level] as List)
        .map((v) => List<int>.from(v))
        .toList();
    paths = List.generate(solution.length, (_) => <int>[]);
    moves = 0;
    result = '';
  }

  static void read(String source) {
    levels = jsonDecode(source);
  }

  int endpoint(int i) =>
      solution.indexWhere((p) => p.first == i || p.last == i);
  @override
  void down(Offset p) {
    final i = cell(p);
    active = endpoint(i);
    if (active >= 0) {
      paths[active] = [i];
      touched = true;
    }
  }

  @override
  void drag(Offset p) {
    if (active < 0) return;
    final i = cell(p), path = paths[active], last = path.last;
    if (i == last) return;
    int dx = i % columns - last % columns, dy = i ~/ columns - last ~/ columns;
    if (dx != 0 && dy != 0) return;
    final step = dx == 0 ? dy.sign * columns : dx.sign;
    for (int v = last + step; ; v += step) {
      final old = path.indexOf(v);
      if (old >= 0) {
        path.removeRange(old + 1, path.length);
      } else {
        if (path.length > 1 && endpoint(path.last) == active) return;
        final owner = endpoint(v);
        if ((owner >= 0 && owner != active) ||
            paths.any((a) => a != path && a.contains(v))) {
          return;
        }
        path.add(v);
      }
      if (v == i) break;
    }
  }

  @override
  void cancel() {
    active = -1;
    touched = false;
  }

  @override
  void up(Offset p, Offset d) {
    drag(p);
    if (touched) moves++;
    cancel();
    check();
  }

  void check() {
    if (paths.every(
          (p) =>
              p.length > 1 &&
              endpoint(p.first) == endpoint(p.last) &&
              endpoint(p.last) >= 0,
        ) &&
        paths.fold(0, (int sum, p) => sum + p.length) == columns * columns) {
      result = 'Every square connected!';
      final k = '${recordKey}_$level';
      if (moves < (prefs.getInt(k) ?? 99999)) prefs.setInt(k, moves);
      if (options['Puzzle'] == 'Levels') {
        prefs.setInt(levelKey, (level + 1) % 60);
      }
    }
  }

  @override
  List<(String, VoidCallback)> get actions => finished
      ? []
      : [
          (
            'Clear',
            () {
              paths = List.generate(paths.length, (_) => <int>[]);
              moves++;
            },
          ),
        ];
  @override
  String get status =>
      'Puzzle ${level + 1}   ·   $moves moves   ·   Best ${prefs.getInt('${recordKey}_$level') ?? '—'}';
  @override
  void draw(Canvas c, Size s) {
    grid(c, s, (_) => const Color(0xffe8ebf0));
    for (int j = 0; j < paths.length; j++) {
      final paint = Paint()
        ..color = palette[j]
        ..strokeWidth = s.width / columns * .28
        ..strokeCap = StrokeCap.round;
      final path = paths[j];
      for (int k = 1; k < path.length; k++) {
        c.drawLine(tile(path[k - 1], s).center, tile(path[k], s).center, paint);
      }
      for (final end in [solution[j].first, solution[j].last]) {
        final r = tile(end, s);
        c.drawCircle(r.center, r.width * .37, paint);
        if (options['Markers'] == 'Symbols') {
          caption(c, r, String.fromCharCode(65 + j), Colors.white);
        }
      }
    }
  }
}
