import 'package:flutter/material.dart';
import '../arcade/session.dart';
import 'dart:math';

const orbitHopSpec = GameSpec(
  'orbit_hop',
  'Orbit Hop',
  '🪐',
  'Tap when the satellite enters the glowing arc to jump to the next ring.',
  {
    'Mode': ["Classic"],
  },
  OrbitHop.new,
);

class OrbitHop extends Session with RewardedContinue {
  OrbitHop(super.options, super.prefs) : super(id: 'orbit_hop');
  @override
  String get continueDescription => 'Retry this orbit with your current streak.';

  double get _speed => min(4.2, 1.55 + score * .12);
  int get _direction => score % 4 < 2 ? 1 : -1;

  @override
  void restoreForContinue() {
    angle = (target - _direction * (window + .5 * _speed)) % (2 * pi);
  }

  int score = 0;
  double angle = 0, target = 2;
  double get window => max(.24, .54 - score * .012);
  @override
  int get columns => 1;
  @override
  bool get continuous => true;
  @override
  void tick(double dt) {
    angle =
        (angle + dt * _speed * _direction) %
        (2 * pi);
  }

  @override
  void up(Offset p, Offset d) {
    final error = atan2(sin(angle - target), cos(angle - target)).abs();
    if (error > window) {
      result = 'Missed orbit';
      return;
    }
    score++;
    record(score);
    target = (angle + 1.4 + random.nextDouble() * 3) % (2 * pi);
  }

  @override
  String get status => 'Streak $score   ·   Best $best';
  @override
  void draw(Canvas c, Size s) {
    final r = s.width * (.23 + .075 * (score % 3)),
        origin = s.center(Offset.zero);
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xff17233c));
    final nextRadius = s.width * (.23 + .075 * ((score + 1) % 3));
    final ring = Rect.fromCircle(center: origin, radius: nextRadius);
    c.drawCircle(
      origin,
      nextRadius,
      Paint()
        ..color = Colors.blueGrey.shade700
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final radial = Offset(cos(target), sin(target));
    c.drawLine(
      origin + radial * r,
      origin + radial * nextRadius,
      Paint()
        ..color = Colors.amber.shade200
        ..strokeWidth = 2,
    );
    c.drawCircle(
      origin,
      r,
      Paint()
        ..color = Colors.blueGrey
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    c.drawArc(
      Rect.fromCircle(center: origin, radius: r),
      target - window,
      2 * window,
      false,
      Paint()
        ..color = Colors.amber.shade200
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    c.drawArc(
      ring,
      target - window,
      2 * window,
      false,
      Paint()
        ..color = Colors.amber
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round,
    );
    c.drawCircle(
      origin + Offset(cos(angle), sin(angle)) * r,
      10,
      Paint()..color = Colors.cyanAccent,
    );
    caption(
      c,
      Rect.fromCenter(center: origin, width: r, height: r),
      '$score',
      Colors.white,
    );
  }
}
