import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../arcade/session.dart';

const towerSpec = GameSpec(
  'tower',
  'Tower Stack',
  '🏗️',
  'Tap to stack the moving block. Five perfect drops restore width.',
  {
    'Mode': ['Classic'],
    'Skin': ['Terracotta', 'Glacier', 'Garden'],
  },
  Tower.new,
);

class Tower extends Session {
  Tower(super.options, super.prefs) : super(id: 'tower');
  @override
  int get columns => 1;
  @override
  double get aspect => .78;
  static const initialWidth = .6;
  static const _blockMissed = 'Block missed';
  bool _usedAdContinue = false;
  bool get canContinueAfterGameOver =>
      result == _blockMissed && !_usedAdContinue;
  final blocks = <Rect>[const Rect.fromLTWH(.2, 0, initialWidth, .065)];
  double x = 0, dir = 1, camera = 0, comboFlash = 0;
  int score = 0, streak = 0;
  final debris = <(Rect, double, double)>[];
  @override
  bool get continuous => true;
  @override
  void tick(double dt) {
    dt = min(dt, .1);
    final maxX = 1 - blocks.last.width;
    x += dir * min(1.75, .45 + blocks.length * .027) * dt;
    if (x < 0 || x > maxX) {
      x = x.clamp(0, maxX);
      dir = -dir;
    }
    camera += (max(0.0, (blocks.length - 7) * .065) - camera) * min(1, dt * 9);
    comboFlash = max(0, comboFlash - dt);
    for (int i = debris.length - 1; i >= 0; i--) {
      final (r, v, age) = debris[i];
      if (age > 1) {
        debris.removeAt(i);
      } else {
        debris[i] = (r.shift(Offset(v * dt, (age + .2) * dt)), v, age + dt);
      }
    }
  }

  @override
  void up(Offset p, Offset d) {
    final base = blocks.last;
    final perfect = (x - base.left).abs() < .018;
    var left = max(base.left, x), right = min(base.right, x + base.width);
    if (right <= left) {
      result = _blockMissed;
      return;
    }
    final top = -blocks.length * .065;
    if (perfect) {
      left = base.left;
      right = base.right;
      streak++;
      score += 3;
      comboFlash = .55;
      HapticFeedback.lightImpact();
      if (streak % 5 == 0) {
        score += 10;
        final width = min(initialWidth, base.width + .07);
        left = (base.center.dx - width / 2).clamp(0.0, 1 - width);
        right = left + width;
      }
    } else {
      streak = 0;
      score++;
      final off = x < left
          ? Rect.fromLTRB(x, top, left, top + .06)
          : Rect.fromLTRB(right, top, x + base.width, top + .06);
      final velocity = x < left ? -.18 : .18;
      debris.add((off, velocity, 0));
      for (int i = 0; i < 4; i++) {
        final piece = Rect.fromCenter(
          center: off.center,
          width: .009 + random.nextDouble() * .012,
          height: .009,
        );
        debris.add((
          piece,
          velocity * (.5 + random.nextDouble() * 2),
          random.nextDouble() * .12,
        ));
      }
    }
    blocks.add(Rect.fromLTRB(left, top, right, top + .062));
    record(blocks.length - 1);
    dir = blocks.length.isEven ? 1 : -1;
    x = dir == 1 ? 0 : 1 - blocks.last.width;
  }

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;

    final top = blocks.last;
    final width = (top.width + initialWidth) / 2;
    final left = (top.center.dx - width / 2).clamp(0.0, 1 - width);
    blocks[blocks.length - 1] = Rect.fromLTWH(left, top.top, width, top.height);
    x = dir > 0 ? 0 : 1 - width;
    streak = 0;
    comboFlash = 0;
    _usedAdContinue = true;
    result = '';
  }

  @override
  String get status =>
      'Score $score   ·   Height ${blocks.length - 1}   ·   Best $best';
  @override
  String get detail =>
      comboFlash > 0 ? 'Perfect ×$streak' : 'Tap to place the block';
  @override
  void draw(Canvas c, Size s) {
    final hue =
        (switch (options['Skin']) {
              'Glacier' => 195,
              'Garden' => 105,
              _ => 18,
            } +
            blocks.length * 2) %
        360;
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            HSLColor.fromAHSL(1, hue.toDouble(), .55, .85).toColor(),
            Colors.white,
          ],
        ).createShader(Offset.zero & s),
    );
    c.save();
    c.scale(s.width, s.height);
    c.translate(0, .86 + camera);
    void block(Rect r, int i) {
      c.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(.008)),
        Paint()
          ..color = HSLColor.fromAHSL(
            1,
            (hue + i * 7) % 360.0,
            .55,
            .43,
          ).toColor(),
      );
      c.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, .008),
        Paint()..color = Colors.white38,
      );
    }

    for (var i = max(0, blocks.length - 18); i < blocks.length; i++) {
      block(blocks[i], i);
    }
    for (final (r, _, _) in debris) {
      block(r, blocks.length);
    }
    if (!finished) {
      block(
        Rect.fromLTWH(x, -blocks.length * .065, blocks.last.width, .062),
        blocks.length,
      );
    }
    c.restore();
  }
}
