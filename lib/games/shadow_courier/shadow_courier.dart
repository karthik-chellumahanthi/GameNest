import 'package:flutter/material.dart';
import '../arcade/session.dart';
import '../arcade/level_session.dart';
import 'levels.dart';

const shadowCourierSpec = GameSpec(
  'shadow_courier',
  'Shadow Courier',
  '🌘',
  'Swipe one square per turn to reach the gate. Avoid sentries and their next steps, marked with rings.',
  {
    'Mode': ["Classic"],
  },
  ShadowCourier.new,
);

class ShadowCourier extends LevelSession with RewardedContinue {
  ShadowCourier(super.options, super.prefs) : super(id: 'shadow_courier') {
    reset();
  }
  @override
  int get levelCount => levels.length;
  @override
  int get columns => 4 + (level ~/ 5).clamp(0, 2);
  int? _lastSafeSquare;

  @override
  bool get eligibleForContinue => !levelComplete && _lastSafeSquare != null;

  @override
  String get continueDescription => 'Take back the step that alerted the sentry.';

  @override
  void restoreForContinue() {
    player = _lastSafeSquare!;
    moves--; // Patrol positions also depend on the move count.
    _lastSafeSquare = null;
  }

  late int player, exit;
  late Set<int> walls;
  late List<List<int>> patrols;
  @override
  void reset() {
    resetContinue();
    _lastSafeSquare = null;
    final data = levels[level];
    player = data[0] as int;
    exit = data[1] as int;
    walls = (data[2] as List<int>).toSet();
    patrols = data[3] as List<List<int>>;
  }

  bool danger(int to) => patrols.any(
    (p) =>
        to == p[(moves + 1) % 2] ||
        (player == p[(moves + 1) % 2] && to == p[moves % 2]),
  );
  void walk(int to) {
    if (finished || distance(player, to) != 1 || walls.contains(to)) return;
    final caught = danger(to);
    if (caught) _lastSafeSquare = player;
    player = to;
    moves++;
    if (caught) {
      result = 'Spotted by a sentry';
    } else if (player == exit) {
      complete();
    }
  }

  @override
  void up(Offset p, Offset d) {
    final dir = swipe(d);
    if (dir != null) {
      final to = destination(player, dir.$1, dir.$2);
      if (to != null) walk(to);
    }
  }

  @override
  void draw(Canvas c, Size s) {
    grid(
      c,
      s,
      (i) =>
          walls.contains(i) ? const Color(0xff253044) : const Color(0xff46566a),
      label: (i) => i == player
          ? '◆'
          : i == exit
          ? '⚑'
          : '',
    );
    for (final p in patrols) {
      final r = tile(p[moves % 2], s), next = tile(p[(moves + 1) % 2], s);
      c.drawCircle(r.center, r.width * .23, Paint()..color = Colors.redAccent);
      c.drawCircle(
        next.center,
        next.width * .32,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Colors.amber,
      );
    }
  }
}
