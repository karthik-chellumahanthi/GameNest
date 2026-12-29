import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';
import '../arcade/int_board.dart';

const numberSpec = GameSpec(
  'number_merge',
  '2048 Number Puzzle',
  '🔢',
  'Swipe matching numbers together to reach the target.',
  {
    'Mode': ['Classic', 'Easy', 'Hard', 'Endless'],
  },
  NumberMerge.new,
);

class NumberMerge extends Session {
  static const gameOverResult = 'No moves left';

  NumberMerge(super.options, super.prefs) : super(id: 'number_merge') {
    board = IntBoard(columns, columns);
    if (!_restore(prefs.get(saveKey))) {
      spawn();
      spawn();
      save();
    }
    record(board.reduce(max));
    check();
  }

  bool _restore(Object? saved) {
    if (saved is! String) return false;
    Object? decoded;
    try {
      decoded = jsonDecode(saved);
    } on FormatException {
      return false;
    }
    if (decoded is! Map<String, dynamic>) return false;
    final state = _snapshot(
      decoded['board'],
      decoded['score'],
      decoded['continued'],
    );
    if (state == null) return false;
    board.restore(state.$1);
    score = state.$2;
    continued = state.$3;
    _usedAdContinue = decoded['usedAdContinue'] == true;
    undoState = _snapshot(
      decoded['undo'],
      decoded['oldScore'],
      decoded['oldContinued'],
    );
    if (decoded['undo'] != null && undoState == null) {
      save();
    }
    return true;
  }

  (List<int>, int, bool)? _snapshot(
    Object? cells,
    Object? points,
    Object? pastTarget,
  ) {
    if (points is! int ||
        points < 0 ||
        pastTarget is! bool ||
        cells is! List ||
        cells.length != board.length) {
      return null;
    }
    final tiles = <int>[];
    for (final tile in cells) {
      if (tile is! int || (tile != 0 && (tile < 2 || tile & (tile - 1) != 0))) {
        return null;
      }
      tiles.add(tile);
    }
    if (tiles.every((tile) => tile == 0)) return null;
    return (tiles, points, pastTarget);
  }

  @override
  int get columns => mode == 'Easy'
      ? 5
      : mode == 'Hard'
      ? 3
      : 4;
  int get target => mode == 'Hard' ? 512 : 2048;
  String get saveKey => '${recordKey}_save';
  late final IntBoard board;
  int score = 0;
  bool continued = false;
  (List<int>, int, bool)? undoState;
  final merged = <int>{};
  double glow = 0;
  bool _usedAdContinue = false;
  bool get canContinueAfterGameOver =>
      result == gameOverResult && !_usedAdContinue;
  @override
  void replay() {
    prefs.remove(saveKey);
  }

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;

    final smallest = board.reduce(min);
    for (var i = 0; i < board.length; i++) {
      if (board[i] == smallest) board[i] = 0;
    }
    _usedAdContinue = true;
    result = '';
    undoState = null;
    merged.clear();
    glow = 0;
    save();
  }

  void spawn() {
    final empty = [
      for (var i = 0; i < board.length; i++)
        if (board[i] == 0) i,
    ];
    if (empty.isNotEmpty) {
      board[empty[random.nextInt(empty.length)]] = random.nextInt(10) == 0
          ? 4
          : 2;
    }
  }

  Future<bool> save() async {
    try {
      final data = jsonEncode({
        'board': board.toList(),
        'score': score,
        'continued': continued,
        'usedAdContinue': _usedAdContinue,
        'undo': undoState?.$1,
        'oldScore': undoState?.$2,
        'oldContinued': undoState?.$3,
      });
      return await prefs.setString(saveKey, data);
    } catch (error) {
      debugPrint('Could not save 2048: $error');
      return false;
    }
  }

  @override
  String get status => 'Score $score   ·   Highest tile $best';
  @override
  void up(Offset p, Offset d) {
    final dir = swipe(d);
    if (dir != null) move(dir.$1, dir.$2);
  }

  void move(int dx, int dy) {
    final old = List.of(board), oldScore = score;
    merged.clear();
    for (int n = 0; n < columns; n++) {
      final order = [
        for (int k = 0; k < columns; k++)
          dx != 0
              ? n * columns + (dx < 0 ? k : columns - 1 - k)
              : (dy < 0 ? k : columns - 1 - k) * columns + n,
      ];
      final values = [
        for (final i in order)
          if (board[i] != 0) board[i],
      ];
      final out = <int>[];
      for (int j = 0; j < values.length; j++) {
        var v = values[j];
        if (j + 1 < values.length && values[j + 1] == v) {
          v *= 2;
          j++;
          score += v;
          merged.add(order[out.length]);
        }
        out.add(v);
      }
      for (int j = 0; j < columns; j++) {
        board[order[j]] = j < out.length ? out[j] : 0;
      }
    }
    if (!Iterable<int>.generate(board.length).any((i) => board[i] != old[i])) {
      return;
    }
    undoState = (old, oldScore, continued);
    spawn();
    record(board.reduce(max));
    glow = .25;
    save();
    check();
  }

  void check() {
    if (mode != 'Endless' && !continued && board.contains(target)) {
      result = 'Reached $target!';
    } else if (!board.contains(0) &&
        !Iterable<int>.generate(board.length).any(
          (i) =>
              (i % columns + 1 < columns && board[i] == board[i + 1]) ||
              (i + columns < board.length && board[i] == board[i + columns]),
        )) {
      result = gameOverResult;
      prefs.remove(saveKey);
    }
  }

  @override
  List<(String, VoidCallback)> get actions => [
    if (result.startsWith('Reached'))
      (
        'Continue',
        () {
          continued = true;
          result = '';
          save();
          check();
        },
      ),
    if (undoState != null)
      (
        'Undo',
        () {
          board.restore(undoState!.$1);
          score = undoState!.$2;
          continued = undoState!.$3;
          undoState = null;
          result = '';
          merged.clear();
          save();
        },
      ),
  ];
  @override
  bool get continuous => glow > 0;
  @override
  void tick(double dt) {
    glow = max(0, glow - dt);
  }

  @override
  void draw(Canvas c, Size s) {
    grid(
      c,
      s,
      (i) {
        final v = board[i];
        return v == 0
            ? const Color(0xffe4dfed)
            : Color.lerp(
                palette[(v.bitLength - 2) % palette.length],
                Colors.white,
                merged.contains(i) ? glow * 2 : 0,
              )!;
      },
      label: (i) => board[i] == 0 ? '' : '${board[i]}',
      inset: 3,
      scale: (i) => merged.contains(i) ? 1 + sin(pi * glow / .25) * .09 : 1,
    );
  }
}
