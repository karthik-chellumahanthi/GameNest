import 'dart:math' as math;
import 'dart:ui';
import 'package:flame/game.dart';
import 'package:flutter/material.dart'
    show TextPainter, TextSpan, TextStyle, FontWeight;
import 'orchard.dart';

const colors = [
  0xff59639b,
  0xffbe383f,
  0xffeda052,
  0xff854875,
  0xffa4ba52,
  0xffee937d,
  0xffb64158,
  0xffe7b74e,
  0xff99a947,
];
void fruitArt(Canvas c, Offset p, double r, int tier, double angle) {
  c.save();
  c.translate(p.dx, p.dy);
  c.rotate(angle);
  c.scale(r);
  final oval = Rect.fromLTRB(-.94, -.85, .94, .98);
  final color = Color(colors[tier]);
  c.drawOval(
    oval,
    Paint()
      ..shader = Gradient.radial(
        const Offset(-.3, -.4),
        1.6,
        [
          Color.lerp(color, const Color(0xffffe6ba), .42)!,
          color,
          Color.lerp(color, const Color(0xff532e2c), .36)!,
        ],
        const [0, .58, 1],
      ),
  );
  final ink = Paint()
    ..color = const Color(0x774c402d)
    ..strokeWidth = .045;
  if (tier >= 6) {
    for (var i = -2; i <= 2; i++) {
      for (var j = -2; j <= 2; j++) {
        if (i * i + j * j <= 5) {
          c.drawLine(
            Offset(i * .3, j * .3),
            Offset(i * .3 + .07, j * .3 + .09),
            ink,
          );
        }
      }
    }
  }
  if (tier == 5 || tier == 2) {
    c.drawArc(
      Rect.fromLTRB(-.45, -.7, .25, .8),
      -1.2,
      2.5,
      false,
      Paint()
        ..color = const Color(0x556c352d)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .05,
    );
  }
  c.drawOval(
    Rect.fromLTWH(-.57, -.48, .27, .13),
    Paint()..color = const Color(0x99fff4cd),
  );
  final leaf = Path()
    ..moveTo(0, -.72)
    ..quadraticBezierTo(.02, -1.12, .53, -1.05)
    ..quadraticBezierTo(.43, -.7, 0, -.72);
  c.drawPath(leaf, Paint()..color = const Color(0xff416844));
  c.restore();
}

class OrchardBoard extends FlameGame {
  OrchardBoard(
    this.model,
    this.changed,
    this.feedback, {
    this.waitingForDrop = false,
  }) {
    model.onMerge = (p, points, combo) {
      bursts.add((Offset(p.x, p.y), points, combo));
      age = 0;
      feedback();
    };
  }
  final Orchard model;
  final void Function() changed, feedback;
  double aim = 4, accumulator = 0, age = 0;
  bool active = true, reduced = false;
  bool waitingForDrop;
  final bursts = <(Offset, int, int)>[];
  @override
  Color backgroundColor() => const Color(0xfffbefd4);
  void point(double fraction) {
    aim = (8 * fraction)
        .clamp(radii[model.current], 8 - radii[model.current])
        .toDouble();
  }

  void drop() {
    if (active) {
      waitingForDrop = false;
      model.drop(aim);
      point(aim / 8);
      changed();
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!active || waitingForDrop || model.over) return;
    final before = (model.score, (model.warning * 10).floor(), model.over);
    accumulator += math.min(.1, dt);
    while (accumulator >= 1 / 60) {
      accumulator -= 1 / 60;
      model.step();
    }
    age += dt;
    if (age > .55) bursts.clear();
    if (before != (model.score, (model.warning * 10).floor(), model.over)) {
      changed();
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    canvas.save();
    canvas.scale(size.x / 8, size.y / 12);
    final wood = Paint()..color = const Color(0xff966340);
    for (final x in [0.0, 7.9]) {
      canvas.drawRect(Rect.fromLTWH(x, 1.85, .1, 10.15), wood);
    }
    canvas.drawRect(const Rect.fromLTWH(0, 11.87, 8, .13), wood);
    for (double x = .15; x < 8; x += .34) {
      canvas.drawLine(
        Offset(x, 2),
        Offset(x + .18, 2),
        Paint()
          ..color = Color(model.warning > 0 ? 0xffc64135 : 0xffbc926f)
          ..strokeWidth = .035,
      );
    }
    if (!model.over) {
      for (double y = 1.1; y < 11.9; y += .35) {
        canvas.drawCircle(
          Offset(aim, y),
          .018,
          Paint()..color = const Color(0xffad9273),
        );
      }
      fruitArt(canvas, Offset(aim, .7), radii[model.current], model.current, 0);
    }
    for (final f in model.fruits) {
      final p = f.body.position;
      fruitArt(canvas, Offset(p.x, p.y), radii[f.tier], f.tier, f.body.angle);
    }
    canvas.restore();
    for (final (p, points, combo) in bursts) {
      final center = Offset(
        p.dx * size.x / 8,
        p.dy * size.y / 12 - (reduced ? 0 : age * 28),
      );
      if (!reduced) {
        canvas.drawCircle(
          center,
          8 + age * 35,
          Paint()
            ..color = const Color(0x99ffe580)
            ..strokeWidth = 2
            ..style = PaintingStyle.stroke,
        );
      }
      final label = TextPainter(
        text: TextSpan(
          text: combo > 1 ? '+$points (Combo x$combo)' : '+$points',
          style: const TextStyle(
            color: Color(0xff493326),
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, center - Offset(label.width / 2, 18));
    }
  }
}
