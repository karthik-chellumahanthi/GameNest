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
    'Skin': [
      'Jade',
      'Berry',
      'Ocean',
      'Ruby',
      'Amber',
      'Rose',
      'Slate',
      'Red',
      'Black',
      'Pink',
      'Yellow',
      'Orange',
    ],
  },
  Snake.new,
);

class Snake extends Session with SavedRound {
  @override
  bool get savesProgress => mode == 'Endless';

  @override
  RoundData snapshot() => {
    'body': body, 'food': food, 'gold': gold, 'direction': [dx, dy, nx, ny],
    'score': score, 'eaten': eaten, 'continued': _usedAdContinue, 'elapsed': elapsed,
  };

  @override
  void restoreSnapshot(RoundData data) {
    body..clear()..addAll(savedInts(data['body'], max: rows * columns - 1));
    food = savedInt(data['food'], max: rows * columns - 1);
    gold = data['gold'] as bool;
    final d = savedInts(data['direction'], length: 4, min: -1, max: 1);
    dx = d[0]; dy = d[1]; nx = d[2]; ny = d[3];
    requireSave(dx.abs() + dy.abs() == 1 && nx.abs() + ny.abs() == 1 &&
        body.length >= 3 && body.toSet().length == body.length && !body.contains(food));
    score = savedInt(data['score']);
    eaten = savedInt(data['eaten']);
    _usedAdContinue = data['continued'] as bool;
    elapsed = (data['elapsed'] as num).toDouble();
    requireSave(elapsed.isFinite);
  }

  static const gameOverResult = 'Game over';
  static const _startingBody = [136, 135, 134];
  static const _hardRocks = [34, 35, 36, 97, 113, 129, 203, 204];

  // Each route visits every playable cell once with no diagonal steps.
  static final _openRespawnRoute = [
    for (var row = 0; row < 16; row++)
      for (var col = 0; col < 16; col++)
        row * 16 + (row.isEven ? col : 15 - col),
  ];
  // dart format off
  static const _hardRespawnRoute = [
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
    31, 30, 29, 28, 27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17, 16,
    32, 33, 49, 48, 64, 65, 81, 80, 96, 112, 128, 144, 145, 146, 130, 114,
    98, 82, 66, 50, 51, 52, 53, 37, 38, 39, 40, 41, 42, 43, 44, 45,
    46, 47, 63, 62, 61, 60, 59, 58, 57, 56, 55, 54, 70, 69, 68, 67,
    83, 84, 85, 86, 87, 71, 72, 73, 74, 75, 76, 77, 78, 79, 95, 94,
    93, 92, 91, 90, 89, 88, 104, 103, 102, 101, 100, 99, 115, 116, 117, 118,
    119, 120, 121, 105, 106, 107, 108, 109, 110, 111, 127, 126, 125, 124, 123, 122,
    138, 137, 136, 135, 134, 133, 132, 131, 147, 148, 149, 150, 151, 152, 153, 154,
    155, 139, 140, 141, 142, 143, 159, 158, 157, 156, 172, 171, 170, 169, 168, 167,
    166, 165, 164, 163, 162, 161, 160, 176, 177, 178, 179, 180, 181, 182, 183, 184,
    185, 186, 187, 188, 189, 173, 174, 175, 191, 190, 206, 205, 221, 220, 219, 218,
    202, 201, 200, 199, 198, 197, 196, 195, 194, 193, 192, 208, 209, 210, 211, 212,
    213, 214, 215, 216, 217, 233, 232, 231, 230, 229, 228, 227, 226, 225, 224, 240,
    241, 242, 243, 244, 245, 246, 247, 248, 249, 250, 234, 235, 251, 252, 236, 237,
    253, 254, 255, 239, 238, 222, 223, 207,
  ];
  // dart format on

  static const skins = {
    'Jade': Color(0xff18796a),
    'Berry': Color(0xff5455ad),
    'Ocean': Color(0xff2686af),
    'Ruby': Color(0xffab2842),
    'Amber': Color(0xff9c610c),
    'Rose': Color(0xffb3347a),
    'Slate': Color(0xff45566d),
    'Red': Color(0xffdc1d1d),
    'Black': Color(0xff171717),
    'Pink': Color(0xffee57a3),
    'Yellow': Color(0xffe9c000),
    'Orange': Color(0xfffa7800),
  };

  Snake(super.options, super.prefs) : super(id: 'snake') {
    if (mode == 'Hard') {
      rocks.addAll(_hardRocks);
    }
    feed();
  }
  @override
  int get columns => 16;
  final body = [..._startingBody], rocks = <int>{};
  late int food;
  bool gold = false;
  int dx = 1, dy = 0, nx = 1, ny = 0, score = 0, eaten = 0;
  double elapsed = 0, pulse = 0;
  bool _usedAdContinue = false;
  Offset? _swipeOrigin;
  bool _turnedInDrag = false;
  bool get canContinueAfterGameOver =>
      result == gameOverResult && !_usedAdContinue;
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
  // Keep the previous Meadow record keys after removing the board picker.
  @override
  String get recordKey => 'snake_${mode}_${options['Skin'] ?? 'Jade'}_Meadow';

  void _applySwipe(Offset d) {
    final dir = swipe(d);
    if (dir != null && (dir.$1 != -dx || dir.$2 != -dy)) {
      nx = dir.$1;
      ny = dir.$2;
    }
  }

  @override
  bool get screenSwipe => true;

  @override
  void down(Offset p) {
    _swipeOrigin = p;
    _turnedInDrag = false;
  }

  @override
  void drag(Offset p) {
    if (_swipeOrigin == null) return;
    final d = p - _swipeOrigin!;
    if (swipe(d) != null) {
      _applySwipe(d);
      _swipeOrigin = p;
      _turnedInDrag = true;
    }
  }

  @override
  void cancel() {
    _swipeOrigin = null;
    _turnedInDrag = false;
  }

  @override
  void up(Offset p, Offset d) {
    if (_swipeOrigin != null) {
      final step = p - _swipeOrigin!;
      if (!_turnedInDrag) {
        _applySwipe(d);
      } else if (swipe(step) != null) {
        _applySwipe(step);
      }
    } else {
      _applySwipe(d);
    }
    _swipeOrigin = null;
    _turnedInDrag = false;
  }

  @override
  bool get continuous => true;
  @override
  void tick(double dt) {
    elapsed += min(.26, dt);
    pulse = max(0, pulse - dt);
    final delay = mode == 'Easy' ? .26 : max(1 / 6, .22 - eaten * .0025);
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
      result = gameOverResult;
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

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;

    final route = mode == 'Hard' ? _hardRespawnRoute : _openRespawnRoute;
    final length = body.length;
    final head = max(length - 1, route.length ~/ 2).clamp(0, route.length - 2);
    body
      ..clear()
      ..addAll(route.sublist(head + 1 - length, head + 1).reversed);
    final next = route[head + 1];
    dx = nx = next % columns - body.first % columns;
    dy = ny = next ~/ columns - body.first ~/ columns;
    elapsed = -.65;
    pulse = 0;
    _usedAdContinue = true;
    result = '';
    feed();
  }

  @override
  void draw(Canvas c, Size s) {
    final skin = skins[options['Skin']] ?? skins['Jade']!;
    grid(
      c,
      s,
      (i) => rocks.contains(i) ? Colors.blueGrey : const Color(0xffe2efe2),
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
