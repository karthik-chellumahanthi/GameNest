import 'package:flutter/material.dart';
import '../arcade/session.dart';
import '../arcade/level_session.dart';
import 'levels.dart';

const shadowCourierSpec = GameSpec(
  'shadow_courier',
  'Shadow Courier',
  '🌘',
  'Swipe to reach the flag. Tap your diamond to wait a turn. Gold rings show where the guards move next.',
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
  // Keep level unlocks, but score the new routes separately from the old maps.
  @override
  String get recordKey => '${super.recordKey}_patrols';
  @override
  String get detail =>
      'Tap ◆ to wait  ·  Gold rings show the guards’ next steps';

  int? _previousSquare;
  (int square, int turn)? _checkpoint;
  late List<Set<int>> _recoverable;
  double _progress = 1;

  @override
  bool get continuous => _progress < 1;

  @override
  void tick(double dt) {
    _progress = (_progress + dt / .18).clamp(0.0, 1.0);
  }

  @override
  bool get eligibleForContinue => !levelComplete && _checkpoint != null;

  @override
  String get continueDescription =>
      'Return to the last turn with a safe route to the flag.';

  @override
  void restoreForContinue() {
    final (square, turn) = _checkpoint!;
    player = square;
    moves = turn;
    _previousSquare = null;
    _progress = 1;
  }

  late int player, exit;
  late Set<int> walls;
  late List<List<int>> patrols;
  @override
  void reset() {
    resetContinue();
    _previousSquare = null;
    _checkpoint = null;
    _progress = 1;
    final data = levels[level];
    player = data.start;
    exit = data.exit;
    walls = data.walls.toSet();
    patrols = data.patrols;
    _recoverable = _findRecoverableSquares();
  }

  int _sentryAt(List<int> route, int turn) {
    final period = 2 * (route.length - 1);
    final step = turn % period;
    return route[step < route.length ? step : period - step];
  }

  bool _caught(int from, int to, int turn) => patrols.any((route) {
    final next = _sentryAt(route, turn + 1);
    return to == next || (from == next && to == _sentryAt(route, turn));
  });

  bool danger(int to) => _caught(player, to, moves);

  // Work backwards from every possible arrival time. One full patrol cycle
  // covers all future turns, including waits and head-on crossings.
  List<Set<int>> _findRecoverableSquares() {
    int cycle = 1;
    for (final route in patrols) {
      final period = 2 * (route.length - 1);
      cycle = cycle ~/ cycle.gcd(period) * period;
    }
    final safe = List.generate(cycle, (_) => {exit});
    final queue = [for (int t = 0; t < cycle; t++) (exit, t)];
    for (int i = 0; i < queue.length; i++) {
      final (to, arrival) = queue[i];
      final turn = (arrival - 1) % cycle;
      for (final (dx, dy) in const [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final from = destination(to, dx, dy);
        if (from == null ||
            walls.contains(from) ||
            safe[turn].contains(from) ||
            patrols.any((route) => _sentryAt(route, turn) == from) ||
            _caught(from, to, turn)) {
          continue;
        }
        safe[turn].add(from);
        queue.add((from, turn));
      }
    }
    return safe;
  }

  void walk(int to) {
    if (finished ||
        to < 0 ||
        to >= rows * columns ||
        distance(player, to) > 1 ||
        walls.contains(to)) {
      return;
    }
    if (_recoverable[moves % _recoverable.length].contains(player)) {
      _checkpoint = (player, moves);
    }
    final caught = danger(to);
    _previousSquare = player;
    player = to;
    moves++;
    if (caught) {
      result = 'Spotted by a sentry';
    } else if (player == exit) {
      complete();
    }
    _progress = finished ? 1 : 0;
  }

  @override
  void up(Offset p, Offset d) {
    final dir = swipe(d);
    if (dir != null) {
      final to = destination(player, dir.$1, dir.$2);
      if (to != null) walk(to);
    } else if (cell(p) == player) {
      walk(player);
    }
  }

  @override
  void draw(Canvas c, Size s) {
    grid(
      c,
      s,
      (i) => walls.contains(i)
          ? const Color(0xff192333)
          : i == exit
          ? const Color(0xff137865)
          : const Color(0xff46566a),
      label: (i) => i == exit ? '⚑' : '',
    );
    final unit = s.width / columns;
    final mortar = Paint()
      ..color = const Color(0xff344156)
      ..strokeWidth = unit * .035;
    for (final wall in walls) {
      final r = tile(wall, s).deflate(unit * .09);
      c.drawLine(r.centerLeft, r.centerRight, mortar);
      c.drawLine(r.topCenter, r.center, mortar);
    }
    for (final route in patrols) {
      _drawPatrol(c, s, route, unit);
    }
    final courier = _position(s, _previousSquare ?? player, player);
    if (finished && !levelComplete) {
      c.drawCircle(courier, unit * .32, Paint()..color = Colors.redAccent);
    }
    c.drawCircle(
      courier,
      unit * .245,
      Paint()..color = const Color(0xff163452),
    );
    final radius = unit * .19;
    c.drawPath(
      Path()
        ..moveTo(courier.dx, courier.dy - radius)
        ..lineTo(courier.dx + radius, courier.dy)
        ..lineTo(courier.dx, courier.dy + radius)
        ..lineTo(courier.dx - radius, courier.dy)
        ..close(),
      Paint()..color = const Color(0xffa3f8ff),
    );
  }

  Offset _position(Size s, int from, int to) {
    final end = tile(to, s).center;
    if (!continuous) return end;
    return Offset.lerp(
      tile(from, s).center,
      end,
      Curves.easeOut.transform(_progress),
    )!;
  }

  void _drawPatrol(Canvas c, Size s, List<int> route, double unit) {
    final track = Paint()
      ..color = const Color(0xffffad99)
      ..strokeWidth = unit * .042;
    for (int i = 0; i < route.length; i++) {
      final point = tile(route[i], s).center;
      if (i > 0) c.drawLine(tile(route[i - 1], s).center, point, track);
      c.drawCircle(point, unit * .06, track);
    }

    final square = _sentryAt(route, moves);
    final current = tile(square, s).center;
    final next = tile(_sentryAt(route, moves + 1), s).center;
    final step = next - current;
    final side = Offset(-step.dy, step.dx);
    final guide = Paint()
      ..color = Colors.amber
      ..strokeWidth = unit * .05
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    c.drawCircle(next, unit * .34, guide);
    final tip = current + step * .58;
    c.drawLine(current + step * .42 + side * .10, tip, guide);
    c.drawLine(current + step * .42 - side * .10, tip, guide);

    final position = _position(s, _sentryAt(route, moves - 1), square);
    c.drawCircle(
      position,
      unit * .24,
      Paint()..color = const Color(0xff58192b),
    );
    c.drawCircle(position, unit * .19, Paint()..color = Colors.redAccent);
    c.drawCircle(
      position + step * .08,
      unit * .052,
      Paint()..color = Colors.white,
    );
  }
}
