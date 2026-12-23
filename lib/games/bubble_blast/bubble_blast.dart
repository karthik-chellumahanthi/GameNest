import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/level_session.dart';
import '../arcade/session.dart';

const bubbleBlastSpec = GameSpec(
  'bubble_blast',
  'Bubble Blast',
  '🫧',
  'Aim, bounce and pop matching bubbles before they reach the line.',
  {
    'Mode': ['Classic', 'Endless'],
  },
  BubbleBlast.new,
  iconAsset: 'assets/arcade/bubble_blast.webp',
);

typedef Cell = (int, int); // row, column

class BubbleBlast extends LevelSession with RewardedContinue, SavedRound {
  @override
  bool get savesProgress => endless;

  @override
  RoundData snapshot() => {
    'bubbles': [for (final e in bubbles.entries) [e.key.$1, e.key.$2, e.value]],
    'current': current, 'next': next, 'seed': incomingSeed, 'ceiling': ceiling,
    'score': score, 'wave': wave, 'moves': moves, 'descent': descent, 'target': target,
    'aim': [aim.dx, aim.dy], if (shot != null) 'shot': [shot!.dx, shot!.dy],
  };

  @override
  void restoreSnapshot(RoundData data) {
    int color(dynamic n) => savedInt(n, max: colors.length - 1);
    Offset vector(dynamic pair) {
      final v = Offset((pair[0] as num).toDouble(), (pair[1] as num).toDouble());
      requireSave(v.isFinite);
      return v;
    }
    ceiling = data['ceiling'] as int;
    bubbles.clear();
    for (final b in data['bubbles'] as List) {
      final r = savedInt(b[0], min: ceiling, max: ceiling + 15);
      final cell = (r, savedInt(b[1], max: width(r) - 1));
      requireSave(!bubbles.containsKey(cell));
      bubbles[cell] = color(b[2]);
    }
    current = color(data['current']);
    next = color(data['next']);
    incomingSeed = savedInt(data['seed']);
    score = savedInt(data['score']);
    wave = savedInt(data['wave']);
    moves = savedInt(data['moves']);
    descent = savedTime(data['descent']);
    target = savedTime(data['target']);
    aim = vector(data['aim']);
    shot = data['shot'] == null ? null : vector(data['shot']);
    requireSave(bubbles.isNotEmpty && descent <= target && target < 2 &&
        (aim.distance - 1).abs() < .001 && aim.dy < 0);
  }

  BubbleBlast(super.options, super.prefs) : super(id: 'bubble_blast') {
    reset();
  }
  static const openings = [
    ['00110011', '0011001'],
    ['00112200', '0112200', '00...11.'],
    ['00110022', '..11.22', '..22....'],
    ['00112233', '0112233', '00..2233'],
    ['00112200', '1220011', '22001122', '..00.11'],
    ['00112233', '0332211', '..2211..', '..33...'],
    ['00112233', '1122330', '22330011', '33...00'],
    ['00112233', '2233001', '11002233', '0011220'],
    ['00112233', '1122003', '22331100', '3300112', '..22..11'],
    ['00112233', '3322110', '11003322', '2233001', '00112233'],
    ['11333113', '3333333', '0002.333', '3301.02'],
    ['01113330', '0300011', '11002.20', '11.1130'],
    ['13311222', '3332222', '11.31110', '222.200'],
    ['22311111', '1113322', '003.3333', '20.0001'],
    ['00111011', '2233022', '22.30112', '22.0000'],
    ['00331221', '3311101', '332221.3', '1.00000'],
    ['33211133', '1110000', '33322.33', '12233.1'],
    ['00221111', '3333322', '.3333311', '3000.11', '223.3022'],
    ['33000222', '2222211', '33.21211', '.000331', '111.3311'],
    ['33320001', '2231113', '22200.03', '000.222', '111.0033'],
    ['33311111', '2110003', '33.00000', '.333311', '.2200100'],
    ['03111110', '0013111', '2220.033', '200.222', '3300.200'],
    ['00011131', '3112223', '300011.3', '333.322', '33311.10'],
    ['00012220', '3222221', '000.1122', '02.1110', '111.0022'],
    ['10003000', '0003022', '033.0211', '.221111', '033333.2', '33.3330'],
    ['33311222', '2201110', '000011.3', '.222311', '1.133311', '2000.33'],
    ['11133033', '3332223', '331.1223', '2222.00', '.0011111', '11022.0'],
    ['33332333', '1111113', '0.033333', '11100.3', '.3011133', '002.200'],
    ['20110110', '0333211', '22.11033', '11.0111', '022.1111', '.133222'],
    ['11111122', '1333111', '3300.222', '00.1333', '.2211111', '000.233'],
  ];
  static const colors = [
    Color(0xffe94c70),
    Color(0xff28bac3),
    Color(0xffffbe46),
    Color(0xff996afa),
  ];
  static const spacing = .8660254, radius = .49, danger = 9.0;
  static const launcher = Offset(4, 10.35);
  final bubbles = <Cell, int>{};
  final falling = <(Offset, int)>[];
  late Random sequence;
  late int current, next, incomingSeed;
  int ceiling = 0, score = 0;
  double descent = 0, target = 0, fallTime = 0;
  Offset aim = const Offset(0, -1);
  Offset? shot;
  bool aiming = false;
  @override
  int get levelCount => openings.length;
  @override
  int get columns => 8;
  bool get endless => mode == 'Endless';
  int wave = 0;
  int get difficulty => endless ? wave : level;
  @override
  int get unlocked => endless ? 0 : super.unlocked;
  @override
  String get recordKey => endless ? 'bubble_blast_endless_best' : super.recordKey;
  @override
  double get aspect => 8 / 11.5;
  int get pace => difficulty < 3
      ? 8
      : difficulty < 7
      ? 6
      : 5;
  @override
  String get status => endless ? 'Wave ${wave + 1} · Score $score · Best $best' : 'Level ${level + 1}/$levelCount · Score $score';
  @override
  bool get continuous => shot != null || target > descent || falling.isNotEmpty;
  @override
  bool get eligibleForContinue =>
      !levelComplete && result == 'Danger line reached';
  @override
  String get continueDescription =>
      'Clear the lowest rows for two rows of breathing room.';
  int width(int row) => row.isEven ? 8 : 7;
  Offset position(Cell c) => Offset(
    c.$2 + (c.$1.isEven ? 0.5 : 1.0),
    .5 + (c.$1 - ceiling + descent) * spacing,
  );
  Iterable<Cell> adjacent(Cell c) sync* {
    final (r, x) = c;
    final diagonal = x + (r.isEven ? -1 : 1);
    for (final n in [
      (r, x - 1),
      (r, x + 1),
      (r - 1, x),
      (r - 1, diagonal),
      (r + 1, x),
      (r + 1, diagonal),
    ]) {
      if (n.$1 >= ceiling && n.$2 >= 0 && n.$2 < width(n.$1)) yield n;
    }
  }

  int pick() =>
      (bubbles.values.toSet().toList()
        ..sort())[sequence.nextInt(bubbles.values.toSet().length)];
  int incoming(int col) =>
      (incomingSeed + col ~/ 2) %
      (difficulty < 2
          ? 2
          : difficulty < 4
          ? 3
          : 4);
  @override
  void reset() {
    resetContinue();
    wave = 0;
    score = 0;
    sequence = endless ? Random() : Random(level + 93);
    startFormation();
  }

  void startFormation() {
    bubbles.clear();
    falling.clear();
    shot = null;
    aiming = false;
    ceiling = 0;
    descent = 0;
    target = 0;
    aim = const Offset(0, -1);
    final rows = endless
        ? openings[sequence.nextInt(min(openings.length, 4 + wave * 2))]
        : openings[level];
    for (var r = 0; r < rows.length; r++) {
      for (var x = 0; x < rows[r].length; x++) {
        final color = int.tryParse(rows[r][x]);
        if (color != null) bubbles[(r, x)] = color;
      }
    }
    current = pick();
    next = pick();
    incomingSeed = difficulty;
  }

  void point(Offset p) {
    final v = Offset(p.dx * 8, p.dy * 11.5) - launcher;
    final angle = atan2(v.dx, -v.dy).clamp(-1.26, 1.26);
    aim = Offset(sin(angle), -cos(angle));
  }

  @override
  void down(Offset p) {
    if (!continuous && !finished) {
      aiming = true;
      point(p);
    }
  }

  @override
  void drag(Offset p) {
    if (aiming) point(p);
  }

  @override
  void cancel() {
    aiming = false;
  }

  @override
  void up(Offset p, Offset d) {
    if (!aiming) return;
    point(p);
    aiming = false;
    shot = launcher;
    moves++;
  }

  Set<Cell> connected(Iterable<Cell> starts, {int? color}) {
    final seen = starts.toSet(), stack = seen.toList();
    while (stack.isNotEmpty) {
      for (final n in adjacent(stack.removeLast())) {
        if (bubbles.containsKey(n) &&
            (color == null || bubbles[n] == color) &&
            seen.add(n)) {
          stack.add(n);
        }
      }
    }
    return seen;
  }

  void detach({required bool reward}) {
    final anchored = connected(bubbles.keys.where((c) => c.$1 == ceiling));
    for (final c in bubbles.keys.toList()) {
      if (!anchored.contains(c)) {
        falling.add((position(c), bubbles.remove(c)!));
        if (reward) score += 20;
      }
    }
    fallTime = 0;
  }

  void land(Cell c) {
    shot = null;
    bubbles[c] = current;
    final cluster = connected([c], color: current);
    if (cluster.length >= 3) {
      for (final n in cluster) {
        bubbles.remove(n);
      }
      score += cluster.length * 10;
      detach(reward: true);
    }
    if (endless && cluster.length >= 3) record(score);
    if (bubbles.isEmpty) {
      if (endless) {
        wave++;
        startFormation();
        return;
      }
      falling.clear();
      complete();
      if (level == levelCount - 1) result = 'All levels complete';
      return;
    }
    target = descent + 1 / pace;
  }

  @override
  void tick(double dt) {
    dt = min(dt, .1);
    if (falling.isNotEmpty) {
      fallTime += dt;
      if (fallTime >= .48) falling.clear();
    }
    if (target > descent) {
      descent = min(target, descent + dt * 1.3);
      if (descent == target) {
        if (descent >= 1 - 1e-8) {
          ceiling--;
          for (var x = 0; x < width(ceiling); x++) {
            bubbles[(ceiling, x)] = incoming(x);
          }
          incomingSeed++;
          descent = target = 0;
        }
        if (bubbles.keys.any((c) => position(c).dy + radius >= danger)) {
          result = 'Danger line reached';
        }
        current = bubbles.containsValue(next) ? next : pick();
        next = pick();
        aim = const Offset(0, -1);
      }
      return;
    }
    if (shot == null) return;
    final steps = max(1, (dt * 18 / .08).ceil());
    for (var i = 0; i < steps; i++) {
      final previous = shot!;
      var p = previous + aim * (dt * 18 / steps);
      if (p.dx < radius || p.dx > 8 - radius) {
        p = Offset(p.dx.clamp(radius, 8 - radius), p.dy);
        aim = Offset(-aim.dx, aim.dy);
      }
      final options = <Cell>{};
      for (final n in bubbles.keys) {
        if ((position(n) - p).distance <= 2 * radius) {
          options.addAll(
            adjacent(n).where(
              (s) =>
                  (position(s) - position(n)).dx * (previous - position(n)).dx +
                      (position(s) - position(n)).dy *
                          (previous - position(n)).dy >=
                  0,
            ),
          );
        }
      }
      if (p.dy <= position((ceiling, 0)).dy) {
        for (var x = 0; x < width(ceiling); x++) {
          options.add((ceiling, x));
        }
      }
      options.removeWhere(bubbles.containsKey);
      if (options.isNotEmpty) {
        final nearest = options.toList()
          ..sort((a, b) => (position(a) - p).distanceSquared
              .compareTo((position(b) - p).distanceSquared));
        // At a seam, two slots can be equally close to the impact point.
        // Prefer the matching group within a small fraction of a bubble.
        final limit = (position(nearest.first) - p).distance + .05;
        final cell = nearest.takeWhile((s) => (position(s) - p).distance <= limit)
            .firstWhere((s) => connected([s], color: current).length >= 3,
                orElse: () => nearest.first);
        land(cell);
        return;
      }
      shot = p;
    }
  }

  @override
  void restoreForContinue() {
    bubbles.removeWhere(
      (c, _) => position(c).dy + radius > danger - 2 * spacing,
    );
    detach(reward: false);
    falling.clear();
    if (!bubbles.containsValue(current)) current = pick();
    if (!bubbles.containsValue(next)) next = pick();
  }

  void orb(Canvas c, Offset p, int color, [double r = radius]) {
    c.drawCircle(p, r, Paint()..color = colors[color]);
    c.drawCircle(
      p + Offset(-r * .27, -r * .34),
      r * .22,
      Paint()..color = Colors.white70,
    );
  }

  @override
  void draw(Canvas c, Size s) {
    c.save();
    c.scale(s.width / 8, s.height / 11.5);
    c.drawRect(
      const Rect.fromLTWH(0, 0, 8, 11.5),
      Paint()..color = const Color(0xff17233d),
    );
    for (final e in bubbles.entries) {
      orb(c, position(e.key), e.value);
    }
    for (final f in falling) {
      orb(c, f.$1 + Offset(0, fallTime * fallTime * 26), f.$2);
    }
    for (double x = 0; x < 8; x += .45) {
      c.drawLine(
        Offset(x, danger),
        Offset(x + .27, danger),
        Paint()
          ..color = Colors.redAccent
          ..strokeWidth = .045,
      );
    }
    if (shot == null) {
      for (var i = 1; i <= 7; i++) {
        c.drawCircle(
          launcher + aim * (.55 + i * .23),
          .045,
          Paint()..color = Colors.white70,
        );
      }
      orb(c, launcher, current);
    } else {
      orb(c, shot!, current);
    }
    orb(c, const Offset(6.15, 10.35), next, .32);
    caption(c, const Rect.fromLTWH(5.5, 10.8, 1.3, .5), 'Next', Colors.white);
    c.restore();
  }
}
