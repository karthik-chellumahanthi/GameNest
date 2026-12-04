import 'package:flutter/material.dart';
import '../arcade/session.dart';
import 'dart:math';

const pocketCurlingSpec = GameSpec(
  'pocket_curling',
  'Pocket Curling',
  '🥌',
  'Drag from the launch stone toward the target and release. A longer drag sends it farther.',
  {
    'Mode': ["Solo", "Two players"],
  },
  PocketCurling.new,
);

class Stone {
  Stone(this.p, this.v, this.owner);
  Offset p, v;
  final int owner;
}

class PocketCurling extends Session {
  PocketCurling(super.options, super.prefs) : super(id: 'pocket_curling');
  static const target = Offset(.5, .25),
      launch = Offset(.5, .88),
      radius = .042;
  final stones = <Stone>[];
  Offset? aim;
  bool sliding = false;
  int shots = 0;
  int get owner => mode == 'Solo' ? 0 : shots % 2;
  @override
  int get columns => 1;
  @override
  bool get continuous => sliding;
  @override
  void down(Offset p) {
    if (!sliding && (p - launch).distance < .14) aim = p;
  }

  @override
  void drag(Offset p) {
    if (aim != null) aim = p;
  }

  @override
  void cancel() {
    aim = null;
  }

  @override
  void up(Offset p, Offset d) {
    if (aim == null) return;
    aim = null;
    final delta = p - launch;
    if (delta.dy >= 0 || delta.distance < .04) return;
    stones.add(
      Stone(
        launch,
        delta / delta.distance * min(1.45, delta.distance * 2.15),
        owner,
      ),
    );
    shots++;
    sliding = true;
  }

  @override
  void tick(double dt) {
    if (!sliding) return;
    final steps = max(1, (min(dt, .15) * 120).ceil());
    for (int k = 0; k < steps; k++) {
      final h = min(dt, .15) / steps;
      for (final a in stones) {
        final speed = a.v.distance;
        if (speed > 0) {
          a.p += a.v * h;
          a.v *= max(0, speed - .83 * h) / speed;
        }
        if (a.p.dx < radius || a.p.dx > 1 - radius) {
          a.p = Offset(a.p.dx.clamp(radius, 1 - radius), a.p.dy);
          a.v = Offset(-a.v.dx * .7, a.v.dy);
        }
        if (a.p.dy < radius || a.p.dy > 1 - radius) {
          a.p = Offset(a.p.dx, a.p.dy.clamp(radius, 1 - radius));
          a.v = Offset(a.v.dx, -a.v.dy * .7);
        }
      }
      for (int i = 0; i < stones.length; i++) {
        for (final b in stones.skip(i + 1)) {
          final a = stones[i], d = b.p - a.p, dist = d.distance;
          if (dist >= 2 * radius) continue;
          final n = dist < 1e-8 ? const Offset(1, 0) : d / dist;
          final correction = n * ((2 * radius - dist) / 2);
          a.p -= correction;
          b.p += correction;
          final v = a.v - b.v, impulse = v.dx * n.dx + v.dy * n.dy;
          if (impulse > 0) {
            a.v -= n * (impulse * .94);
            b.v += n * (impulse * .94);
          }
        }
      }
    }
    sliding = stones.any((s) => s.v.distance > .006);
    if (!sliding && shots == (mode == 'Solo' ? 3 : 6)) {
      double nearest(int p) => stones
          .where((s) => s.owner == p)
          .map((s) => (s.p - target).distance)
          .reduce(min);
      final a = nearest(0);
      if (mode == 'Solo') {
        final score = max(0, 100 - (a * 150).round());
        record(score);
        result = 'Accuracy $score / 100';
      } else {
        final b = nearest(1);
        result = (a - b).abs() < .00001
            ? 'Draw'
            : 'Player ${a < b ? 1 : 2} wins';
      }
    }
  }

  @override
  String get status => mode == 'Solo'
      ? 'Practice   ·   $shots / 3   ·   Best $best'
      : 'Player ${(sliding ? (shots - 1) % 2 : owner) + 1}   ·   $shots / 6';
  @override
  void draw(Canvas c, Size s) {
    final w = s.width;
    c.save();
    c.scale(w);
    c.drawRect(
      const Rect.fromLTWH(0, 0, 1, 1),
      Paint()..color = const Color(0xffe1f1f4),
    );
    for (final (r, color) in [
      (.21, Colors.blue),
      (.15, Colors.white),
      (.08, Colors.redAccent),
    ]) {
      c.drawCircle(target, r, Paint()..color = color);
    }
    void stone(Offset p, int player) {
      c.drawCircle(p, radius, Paint()..color = palette[player]);
      c.drawLine(
        p - const Offset(.02, 0),
        p + const Offset(.02, 0),
        Paint()
          ..strokeWidth = .009
          ..color = Colors.white,
      );
    }

    for (final a in stones) {
      stone(a.p, a.owner);
    }
    if (!sliding && !finished) {
      stone(launch, owner);
      if (aim != null) {
        c.drawLine(
          launch,
          aim!,
          Paint()
            ..strokeWidth = .008
            ..color = palette[owner],
        );
      }
    }
    c.restore();
  }
}
