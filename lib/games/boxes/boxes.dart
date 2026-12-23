import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const boxesSpec = GameSpec(
  'boxes',
  'Dots and Boxes',
  '🔷',
  'Tap between two dots. Completing a box earns another turn.',
  {
    'Mode': [
      'Two players',
      'Easy computer',
      'Medium computer',
      'Hard computer',
    ],
    'Dots': ['3', '5', '7', '10'],
    ...playerColourSettings,
  },
  Boxes.new,
);

class Boxes extends Session with SavedRound {
  @override
  RoundData snapshot() => {
    'horizontal': horizontal, 'vertical': vertical, 'owners': owners, 'turn': turn,
  };

  @override
  void restoreSnapshot(RoundData data) {
    for (final (key, cells) in [('horizontal', horizontal), ('vertical', vertical), ('owners', owners)]) {
      cells.setAll(0, savedInts(data[key], length: cells.length, max: 2));
    }
    turn = savedInt(data['turn'], min: 1, max: 2);
    for (int b = 0; b < owners.length; b++) {
      requireSave((owners[b] != 0) == (filled(b) == 4));
      if (owners[b] != 0) scores[owners[b] - 1]++;
    }
    requireSave(legal.isNotEmpty);
  }

  Boxes(super.options, super.prefs) : super(id: 'boxes');
  @override
  int get columns => int.parse(options['Dots']!);
  int get n => columns;
  int get horizontalCount => n * (n - 1);
  late final horizontal = List.filled(horizontalCount, 0),
      vertical = List.filled(horizontalCount, 0),
      owners = List.filled((n - 1) * (n - 1), 0);
  final scores = [0, 0];
  int turn = 1, lastBox = -1;
  double delay = .25, flash = 0;
  int getEdge(int e) =>
      e < horizontalCount ? horizontal[e] : vertical[e - horizontalCount];
  void setEdge(int e, int v) {
    if (e < horizontalCount) {
      horizontal[e] = v;
    } else {
      vertical[e - horizontalCount] = v;
    }
  }

  List<int> sides(int b) {
    final x = b % (n - 1), y = b ~/ (n - 1);
    return [
      y * (n - 1) + x,
      (y + 1) * (n - 1) + x,
      horizontalCount + y * n + x,
      horizontalCount + y * n + x + 1,
    ];
  }

  Iterable<int> adjacent(int e) sync* {
    if (e < horizontalCount) {
      if (e >= n - 1) yield e - (n - 1);
      if (e < owners.length) yield e;
    } else {
      final v = e - horizontalCount, x = v % n, y = v ~/ n;
      if (x > 0) yield y * (n - 1) + x - 1;
      if (x < n - 1) yield y * (n - 1) + x;
    }
  }

  int filled(int b) => sides(b).where((e) => getEdge(e) != 0).length;
  List<int> get legal => [
    for (int e = 0; e < horizontalCount * 2; e++)
      if (getEdge(e) == 0) e,
  ];
  void play(int e) {
    if (getEdge(e) != 0) return;
    setEdge(e, turn);
    bool claimed = false;
    for (final b in adjacent(e)) {
      if (filled(b) == 4) {
        owners[b] = turn;
        scores[turn - 1]++;
        claimed = true;
        lastBox = b;
        flash = .35;
      }
    }
    if (!claimed) turn = 3 - turn;
    delay = .32;
    if (!owners.contains(0)) {
      final winner = scores[0] == scores[1]
          ? 0
          : scores[0] > scores[1]
          ? 1
          : 2;
      result = winner == 0 ? 'Draw' : '${name(winner)} wins';
      final k = '${recordKey}_played';
      prefs.setInt(k, (prefs.getInt(k) ?? 0) + 1);
      prefs.setInt(
        '${recordKey}_streak',
        winner == 1 ? (prefs.getInt('${recordKey}_streak') ?? 0) + 1 : 0,
      );
    }
  }

  int forcedCost(int e) {
    final changed = [e], queue = adjacent(e).toList();
    setEdge(e, 2);
    int cost = 0;
    while (queue.isNotEmpty) {
      final b = queue.removeLast();
      if (filled(b) != 3) continue;
      final edge = sides(b).firstWhere((i) => getEdge(i) == 0);
      setEdge(edge, 1);
      changed.add(edge);
      for (final k in adjacent(edge)) {
        if (filled(k) == 4) {
          cost++;
        } else if (filled(k) == 3) {
          queue.add(k);
        }
      }
    }
    for (final k in changed) {
      setEdge(k, 0);
    }
    return cost;
  }

  int choose() {
    final choices = legal..shuffle(random);
    if (mode == 'Easy computer') return choices.first;
    for (final e in choices) {
      if (adjacent(e).any((b) => filled(b) == 3)) return e;
    }
    for (final e in choices) {
      if (!adjacent(e).any((b) => filled(b) == 2)) return e;
    }
    if (mode == 'Hard computer') {
      choices.sort((a, b) => forcedCost(a).compareTo(forcedCost(b)));
    }
    return choices.first;
  }

  String name(int p) =>
      p == 2 && mode != 'Two players' ? 'Computer' : 'Player $p';
  @override
  bool get continuous => flash > 0 || (turn == 2 && mode != 'Two players');
  @override
  void tick(double dt) {
    flash = max(0, flash - dt);
    delay -= dt;
    if (delay <= 0 && turn == 2 && mode != 'Two players') play(choose());
  }

  Offset dot(int x, int y) => Offset((x + .5) / n, (y + .5) / n);
  (Offset, Offset) ends(int e) {
    if (e < horizontalCount) {
      final x = e % (n - 1), y = e ~/ (n - 1);
      return (dot(x, y), dot(x + 1, y));
    }
    final i = e - horizontalCount;
    return (dot(i % n, i ~/ n), dot(i % n, i ~/ n + 1));
  }

  @override
  void up(Offset p, Offset d) {
    if (turn == 2 && mode != 'Two players') return;
    double nearest = .46 / n;
    int? pick;
    for (int e = 0; e < 2 * horizontalCount; e++) {
      final (a, b) = ends(e);
      final dist = (p - (a + b) / 2).distance;
      if (dist < nearest) {
        nearest = dist;
        pick = e;
      }
    }
    if (pick != null) play(pick);
  }

  Color color(int player) => playerColour(options, player);
  @override
  String get status => '${name(turn)}   ·   ${scores.join(" – ")}';
  @override
  String get detail =>
      'Matches ${prefs.getInt('${recordKey}_played') ?? 0}   ·   Player 1 streak ${prefs.getInt('${recordKey}_streak') ?? 0}';
  @override
  void draw(Canvas c, Size s) {
    c.save();
    c.scale(s.width);
    for (int b = 0; b < owners.length; b++) {
      if (owners[b] != 0) {
        c.drawRect(
          dot(b % (n - 1), b ~/ (n - 1)) & Size.square(1 / n),
          Paint()
            ..color = color(
              owners[b],
            ).withValues(alpha: b == lastBox ? 0.35 + flash : .35),
        );
      }
    }
    for (int e = 0; e < 2 * horizontalCount; e++) {
      final (a, b) = ends(e);
      c.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = (getEdge(e) == 0 ? 0.02 : .12) / n
          ..color = getEdge(e) == 0 ? Colors.black12 : color(getEdge(e)),
      );
    }
    for (int i = 0; i < n * n; i++) {
      c.drawCircle(
        dot(i % n, i ~/ n),
        .09 / n,
        Paint()..color = Colors.black87,
      );
    }
    c.restore();
  }
}
