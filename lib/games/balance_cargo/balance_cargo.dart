import 'package:flutter/material.dart';
import '../arcade/session.dart';
import 'dart:math';

const balanceCargoSpec = GameSpec(
  'balance_cargo',
  'Balance Cargo',
  '⚖️',
  'Drag the crate from the top onto the beam. Balance weight and distance from the centre.',
  {
    'Mode': ["Classic"],
  },
  BalanceCargo.new,
);

class BalanceCargo extends Session with RewardedContinue {
  BalanceCargo(super.options, super.prefs) : super(id: 'balance_cargo') {
    weight = roll();
    next = roll();
  }
  late List<int> _stableLoads;
  late int _stableScore, _stableWeight, _stableNext;

  @override
  String get continueDescription => 'Return to the last balanced load and retry the crate.';

  @override
  void restoreForContinue() {
    loads.setAll(0, _stableLoads);
    score = _stableScore;
    weight = _stableWeight;
    next = _stableNext;
    danger = 0;
    tilt = torque / 90;
    held = null;
  }

  int roll() => 1 + random.nextInt(4);
  late int weight, next;
  int score = 0;
  final loads = List.filled(8, 0);
  double danger = 0, tilt = 0;
  Offset? held;
  int arm(int i) => 2 * i - 7;
  int get torque =>
      List.generate(8, (i) => loads[i] * arm(i)).reduce((a, b) => a + b);
  @override
  int get columns => 8;
  @override
  int get rows => 8;
  @override
  bool get continuous =>
      danger > 0 ||
      torque.abs() > 14 ||
      (torque.clamp(-30, 30) / 90 - tilt).abs() > .0001;
  @override
  void down(Offset p) {
    if (p.dy < .43) held = p;
  }

  @override
  void drag(Offset p) {
    if (held != null) held = p;
  }

  @override
  void cancel() {
    held = null;
  }

  @override
  void up(Offset p, Offset d) {
    if (held == null) return;
    held = null;
    if (p.dy < .43) return;
    if (torque.abs() <= 14) {
      _stableLoads = List.of(loads);
      _stableScore = score;
      _stableWeight = weight;
      _stableNext = next;
    }
    loads[(p.dx * 8).floor().clamp(0, 7)] += weight;
    score++;
    record(score);
    weight = next;
    next = roll();
  }

  @override
  void tick(double dt) {
    tilt += (torque.clamp(-30, 30) / 90 - tilt) * min(1, dt * 8);
    danger = torque.abs() > 14 ? danger + dt : 0;
    if (danger >= 1) result = 'The cargo tipped';
  }

  @override
  String get status => 'Placed $score   ·   Next $next kg   ·   Best $best';
  @override
  String get detail => torque.abs() > 14
      ? 'Overbalanced! Load the lighter side'
      : 'Keep the turning force within ±14   ·   Current $torque';
  @override
  void draw(Canvas c, Size s) {
    final w = s.width;
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xfff7efda));
    final origin = Offset(w * .5, w * .69);
    c.drawPath(
      Path()
        ..moveTo(origin.dx, origin.dy)
        ..relativeLineTo(-.09 * w, .2 * w)
        ..relativeLineTo(.18 * w, 0)
        ..close(),
      Paint()..color = Colors.blueGrey,
    );
    c.save();
    c.translate(origin.dx, origin.dy);
    c.rotate(tilt);
    c.drawRect(
      Rect.fromLTWH(-w * .5, 0, w, .025 * w),
      Paint()..color = Colors.brown,
    );
    for (int i = 0; i < 8; i++) {
      final rect = Rect.fromLTWH(
        -w * .5 + i * w / 8,
        -w * .12,
        w / 8 - 2,
        w * .12,
      );
      c.drawRect(
        rect,
        Paint()
          ..color = loads[i] > 0
              ? Colors.brown.shade400
              : Colors.brown.shade100,
      );
      caption(c, rect, '${loads[i]}', Colors.black87);
    }
    c.restore();
    final meter = Rect.fromLTWH(w * .14, w * .93, w * .72, w * .025);
    c.drawRect(meter, Paint()..color = Colors.deepOrange.shade300);
    c.drawRect(
      Rect.fromCenter(
        center: meter.center,
        width: meter.width * 14 / 30,
        height: meter.height,
      ),
      Paint()..color = palette[0],
    );
    c.drawCircle(
      meter.center + Offset(torque.clamp(-30, 30) * meter.width / 60, 0),
      meter.height * .8,
      Paint()..color = Colors.black87,
    );
    final p = held ?? const Offset(.5, .21);
    final r = Rect.fromCenter(
      center: Offset(p.dx * w, p.dy * w),
      width: .19 * w,
      height: .16 * w,
    );
    c.drawRect(r, Paint()..color = palette[weight - 1]);
    caption(c, r, '$weight kg', Colors.white);
  }
}
