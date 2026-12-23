import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../arcade/session.dart';

const brickSpec = GameSpec(
  'bricks',
  'Brick Breaker',
  '🧱',
  'Drag the paddle. Tap to launch and clear the bricks.',
  {
    'Mode': ['Arcade'],
  },
  Bricks.new,
  iconAsset: 'assets/arcade/brick_breaker_icon.webp',
);

class Brick {
  Brick(this.base, this.maxHp, this.moving) : hp = maxHp;
  final Rect base;
  final int maxHp;
  final bool moving;
  int hp;
  Rect at(double t) =>
      moving ? base.shift(Offset(.034 * sin(t * 1.7), 0)) : base;
}

class Ball {
  Ball(this.p, this.v);
  Offset p, v;
}

class Bricks extends Session {
  static const _gameOver = 'Game over';
  static const _completedKey = 'bricks_highest_completed';

  static int startingLevel(SharedPreferences prefs) {
    final completed = prefs.get(_completedKey);
    return completed is int && completed > 0 && completed < 0x7fffffff
        ? completed + 1
        : 1;
  }

  Bricks(super.options, super.prefs) : super(id: 'bricks') {
    level = startingLevel(prefs);
    buildLevel();
  }
  @override
  int get columns => 1;
  @override
  double get aspect => .74;
  late int level;
  int score = 0, lives = 1;
  Future<bool>? _checkpointWrite;

  Future<bool> _saveCompletedLevel(int completed) async {
    try {
      return await prefs.setInt(_completedKey, completed);
    } catch (_) {
      return false;
    }
  }

  Future<bool> confirmCheckpoint() async {
    final pending = _checkpointWrite;
    if (pending == null || await pending) return true;
    // SharedPreferences updates its memory cache before writing to disk.
    final completed = max(level, startingLevel(prefs)) - 1;
    final retry = _saveCompletedLevel(completed);
    _checkpointWrite = retry;
    return retry;
  }

  bool _usedAdContinue = false;
  bool _heartSpawnedThisGame = false;
  bool get canContinueAfterGameOver => result == _gameOver && !_usedAdContinue;
  double paddle = .5, clock = 0, wide = 0, slow = 0, shield = 0;
  final bricks = <Brick>[], balls = <Ball>[], drops = <(Offset, int)>[];
  double get width => wide > 0 ? 0.3 : .19;
  void buildLevel() {
    balls.clear();
    drops.clear();
    bricks.clear();
    for (int y = 0; y < min(8, level + 3); y++) {
      for (int x = 0; x < 8; x++) {
        if (level > 1 && (x + y + level) % 7 == 0) continue;
        final hp = level >= 3 && y == 2 && x % 4 == 1
            ? -1
            : (x + y + level) % 9 == 0
            ? 3
            : (x + 2 * y) % 4 == 0
            ? 2
            : 1;
        bricks.add(
          Brick(
            Rect.fromLTWH(.04 + x * .116, .09 + y * .048, .108, .037),
            hp,
            level > 2 && y == 0,
          ),
        );
      }
    }
  }

  void steer(Offset p) => paddle = p.dx.clamp(width / 2, 1 - width / 2);
  @override
  void down(Offset p) => steer(p);
  @override
  void drag(Offset p) => steer(p);
  @override
  void up(Offset p, Offset d) {
    steer(p);
    if (balls.isEmpty && d.distance < .06) {
      balls.add(Ball(Offset(paddle, .88), const Offset(.24, -.48)));
    }
  }

  void power(int k) {
    switch (k) {
      case 0:
        wide = 12;
      case 1:
        if (balls.isNotEmpty && balls.length < 6) {
          final b = balls.first;
          balls.add(Ball(b.p, Offset(-b.v.dx + .05, -b.v.dy.abs())));
        }
      case 2:
        slow = 9;
      case 3:
        lives++;
      case 4:
        shield = 10;
    }
  }

  @override
  bool get continuous =>
      balls.isNotEmpty ||
      drops.isNotEmpty ||
      wide > 0 ||
      slow > 0 ||
      shield > 0 ||
      bricks.any((brick) => brick.moving);
  @override
  void tick(double dt) {
    dt = min(dt, .1);
    clock += dt;
    wide = max(0, wide - dt);
    slow = max(0, slow - dt);
    shield = max(0, shield - dt);
    paddle = paddle.clamp(width / 2, 1 - width / 2);
    final falling = balls.isNotEmpty;
    for (int i = drops.length - 1; i >= 0; i--) {
      final (p, k) = drops[i];
      final next = p + Offset(0, .3 * dt);
      if (next.dy >= .9 && (next.dx - paddle).abs() < width / 2 + .018) {
        drops.removeAt(i);
        power(k);
      } else if (next.dy > 1) {
        drops.removeAt(i);
      } else {
        drops[i] = (next, k);
      }
    }
    for (final b in List.of(balls)) {
      final speed = b.v.distance * (slow > 0 ? 0.65 : 1);
      final steps = max(1, (dt * speed / .005).ceil());
      for (int j = 0; j < steps; j++) {
        final old = b.p;
        var pos = b.p + b.v * (dt / steps * (slow > 0 ? 0.65 : 1));
        if (pos.dx < .012 || pos.dx > .988) {
          b.v = Offset(-b.v.dx, b.v.dy);
          pos = Offset(pos.dx.clamp(.012, .988), pos.dy);
        }
        if (pos.dy < .012) {
          b.v = Offset(b.v.dx, b.v.dy.abs());
          pos = Offset(pos.dx, .012);
        }
        if (b.v.dy > 0 &&
            old.dy <= .892 &&
            pos.dy >= .892 &&
            (pos.dx - paddle).abs() <= width / 2 + .01) {
          final angle = ((pos.dx - paddle) / (width / 2)).clamp(-1, 1) * 1.12;
          b.v = Offset(sin(angle), -cos(angle)) * min(.95, .52 + level * .035);
          pos = Offset(pos.dx, .891);
        }
        if (pos.dy > .98 && shield > 0) {
          b.v = Offset(b.v.dx, -b.v.dy.abs());
          pos = Offset(pos.dx, .98);
        }
        if (pos.dy > 1.02) {
          balls.remove(b);
          break;
        }
        for (final brick in bricks) {
          final rect = brick.at(clock).inflate(.009);
          if (!rect.contains(pos)) continue;
          if (old.dy <= rect.top || old.dy >= rect.bottom) {
            b.v = Offset(b.v.dx, -b.v.dy);
          } else {
            b.v = Offset(-b.v.dx, b.v.dy);
          }
          pos = old;
          if (brick.hp > 0 && --brick.hp == 0) {
            score += [0, 10, 30, 100][brick.maxHp];
            record(score);
            if (random.nextInt(10) == 0) {
              const commonPowerUps = [0, 1, 2, 4];
              // One in 20 drops is a heart while the game is eligible.
              final heart = !_heartSpawnedThisGame && random.nextInt(20) == 0;
              final kind = heart ? 3 : commonPowerUps[random.nextInt(commonPowerUps.length)];
              if (heart) _heartSpawnedThisGame = true;
              drops.add((rect.center, kind));
            }
            bricks.remove(brick);
          }
          break;
        }
        b.p = pos;
      }
    }
    if (bricks.every((b) => b.hp < 0)) {
      if (level >= startingLevel(prefs)) {
        _checkpointWrite = _saveCompletedLevel(level);
      }
      level++;
      buildLevel();
    } else if (falling && balls.isEmpty) {
      if (--lives == 0) result = _gameOver;
    }
  }

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;
    _usedAdContinue = true;
    lives = 1;
    result = '';
  }

  @override
  String get status =>
      'Level $level   ·   $score pts   ·   ♥ $lives   ·   Best $best';
  @override
  String get detail => finished
      ? 'No balls left'
      : balls.isEmpty
      ? 'Tap to launch'
      : powerUpGuide;

  static const powerUpGuide =
      '↔\u00a0Wide   ⚽\u00a0Multiball   ❄\u00a0Slow   ♥\u00a0Life   ▰\u00a0Shield';
  @override
  void draw(Canvas c, Size s) {
    c.save();
    c.scale(s.width, s.height);
    c.drawRect(
      const Rect.fromLTWH(0, 0, 1, 1),
      Paint()..color = const Color(0xff192641),
    );
    for (final brick in bricks) {
      final r = brick.at(clock);
      c.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(.008)),
        Paint()
          ..color = switch (brick.hp) {
            -1 => Colors.blueGrey,
            3 => Colors.amber,
            2 => Colors.pinkAccent,
            _ => Colors.tealAccent,
          },
      );
      for (int j = 1; j < brick.hp; j++) {
        c.drawCircle(
          Offset(r.left + .018 * j, r.center.dy),
          .004,
          Paint()..color = Colors.black54,
        );
      }
    }
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(paddle - width / 2, .9, width, .018),
        const Radius.circular(.009),
      ),
      Paint()..color = Colors.white,
    );
    if (shield > 0) {
      c.drawRect(
        const Rect.fromLTWH(0, .984, 1, .009),
        Paint()..color = Colors.cyanAccent,
      );
    }
    for (final b
        in balls.isEmpty ? [Ball(Offset(paddle, .88), Offset.zero)] : balls) {
      c.drawOval(
        Rect.fromCenter(center: b.p, width: .025, height: .025 * aspect),
        Paint()..color = Colors.white,
      );
    }
    c.restore();
    for (final (p, k) in drops) {
      final r = Rect.fromCenter(
        center: Offset(p.dx * s.width, p.dy * s.height),
        width: 26,
        height: 26,
      );
      c.drawCircle(r.center, 13, Paint()..color = palette[k]);
      caption(c, r, const ['↔', '⚽', '❄', '♥', '▰'][k], Colors.white);
    }
  }
}
