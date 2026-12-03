import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const snakeSpec = GameSpec(
  'snake',
  'Snake',
  '🐍',
  'Swipe to steer. Eat food and keep your tail clear.',
  {
    'Mode': ['Easy', 'Medium', 'Hard', 'Endless'],
    'Skin': ['Jade', 'Berry', 'Ocean'],
    'Board': ['Meadow', 'Night'],
  },
  Snake.new,
);

class Snake extends Session {
  Snake(super.options, super.prefs) : super(id: 'snake') {
    if (mode == 'Hard') {
      for (final i in [34, 35, 36, 97, 113, 129, 203, 204]) {
        rocks.add(i);
      }
    }
    feed();
  }
  @override
  int get columns => 16;
  final body = [136, 135, 134], rocks = <int>{};
  late int food;
  bool gold = false;
  int dx = 1, dy = 0, nx = 1, ny = 0, score = 0, eaten = 0;
  double elapsed = 0, pulse = 0;
  void feed() {
    final empty = [
      for (int i = 0; i < 256; i++)
        if (!body.contains(i) && !rocks.contains(i)) i,
    ];
    if (empty.isEmpty) {
      result = 'Board complete!';
      return;
    }
    food = empty[random.nextInt(empty.length)];
    gold = random.nextInt(8) == 0;
  }

  @override
  String get status => 'Score $score   ·   Best $best';
  @override
  void up(Offset p, Offset d) {
    final dir = swipe(d);
    if (dir != null && (dir.$1 != -dx || dir.$2 != -dy)) {
      nx = dir.$1;
      ny = dir.$2;
    }
  }

  @override
  bool get continuous => true;
  @override
  void tick(double dt) {
    elapsed += min(.26, dt);
    pulse = max(0, pulse - dt);
    final delay = switch (mode) {
      'Easy' => .26,
      'Hard' => .105,
      'Medium' => max(.095, .22 - eaten * .006),
      _ => .16,
    };
    if (elapsed < delay) return;
    elapsed -= delay;
    advance();
  }

  void advance() {
    dx = nx;
    dy = ny;
    int x = body.first % 16 + dx, y = body.first ~/ 16 + dy;
    if (mode == 'Endless') {
      x %= 16;
      y %= 16;
    }
    final next = y * 16 + x;
    final grows = next == food;
    if (x < 0 ||
        x >= 16 ||
        y < 0 ||
        y >= 16 ||
        rocks.contains(next) ||
        body.take(body.length - (grows ? 0 : 1)).contains(next)) {
      result = 'Game over';
      return;
    }
    body.insert(0, next);
    if (grows) {
      eaten++;
      score += (gold ? 50 : 10) + (eaten % 5 == 0 ? 25 : 0);
      record(score);
      pulse = .24;
      feed();
    } else {
      body.removeLast();
    }
  }

  @override
  void draw(Canvas c, Size s) {
    final skin =
        palette[['Jade', 'Berry', 'Ocean'].indexOf(options['Skin']!) * 2];
    grid(
      c,
      s,
      (i) => rocks.contains(i)
          ? Colors.blueGrey
          : options['Board'] == 'Night'
          ? const Color(0xff233343)
          : const Color(0xffe2efe2),
      inset: .4,
    );
    for (final i in body) {
      final rect = tile(i, s).deflate(1);
      c.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(rect.width * .28)),
        Paint()
          ..color = i == body.first
              ? Color.lerp(skin, Colors.black, .2)!
              : skin,
      );
    }
    final head = tile(body.first, s);
    c.drawCircle(
      head.center + Offset(dx * head.width * .21, dy * head.width * .21),
      head.width * .09,
      Paint()..color = Colors.white,
    );
    if (!body.contains(food)) {
      final r = tile(food, s);
      c.drawCircle(
        r.center,
        r.width * .36,
        Paint()..color = gold ? Colors.amber : Colors.deepOrange,
      );
    }
    if (pulse > 0) {
      c.drawCircle(
        head.center,
        head.width * (1 - pulse),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.orange,
      );
    }
  }
}
