import 'package:flutter/material.dart';
import '../arcade/session.dart';
import '../arcade/level_session.dart';
import 'levels.dart';

const pipeGardenSpec = GameSpec(
  'pipe_garden',
  'Pipe Garden',
  '🌿',
  'Tap to rotate pipes. Water every plant from the blue source and close every leak.',
  {
    'Mode': ["Classic"],
  },
  PipeGarden.new,
);

class PipeGarden extends LevelSession {
  PipeGarden(super.options, super.prefs) : super(id: 'pipe_garden') {
    reset();
  }
  @override
  int get levelCount => levels.length;
  @override
  int get columns => 4 + (level ~/ 5).clamp(0, 2);
  late List<int> pipes;
  final wet = <int>{};
  bool leaking = false;
  int? hintCell;
  @override
  List<(String, VoidCallback)> get actions => [
    ...super.actions,
    ('Hint', () => hintCell = List.generate(pipes.length, (i) => i)
        .firstWhere((i) => pipes[i] != solvedPipes[level][i])),
  ];
  @override
  String get detail => hintCell == null ? '' : 'Rotate the highlighted pipe to match the gold guide.';
  static const directions = [(0, -1), (1, 0), (0, 1), (-1, 0)];
  @override
  void reset() {
    hintCell = null;
    pipes = List.of(levels[level]);
    flow();
  }

  void flow() {
    wet.clear();
    leaking = false;
    final queue = [0];
    while (queue.isNotEmpty) {
      final i = queue.removeLast();
      if (!wet.add(i)) continue;
      for (int d = 0; d < 4; d++) {
        if (pipes[i] & (1 << d) == 0) continue;
        final (x, y) = directions[d];
        final j = destination(i, x, y);
        if (j == null || pipes[j] & (1 << ((d + 2) % 4)) == 0) {
          leaking = true;
        } else if (!wet.contains(j)) {
          queue.add(j);
        }
      }
    }
  }

  void rotate(int i) {
    pipes[i] = ((pipes[i] << 1) | (pipes[i] >> 3)) & 15;
    if (i == hintCell && pipes[i] == solvedPipes[level][i]) hintCell = null;
    moves++;
    flow();
    if (!leaking && wet.length == pipes.length) complete();
  }

  @override
  void up(Offset p, Offset d) => rotate(cell(p));
  @override
  void draw(Canvas c, Size s) {
    grid(c, s, (_) => const Color(0xffe5ecdf));
    for (int i = 0; i < pipes.length; i++) {
      final r = tile(i, s),
          paint = Paint()
            ..color = wet.contains(i) ? Colors.teal : Colors.blueGrey
            ..strokeWidth = r.width * .15
            ..strokeCap = StrokeCap.round;
      for (int d = 0; d < 4; d++) {
        if (pipes[i] & (1 << d) != 0) {
          final (x, y) = directions[d];
          c.drawLine(
            r.center,
            r.center + Offset(x * r.width / 2, y * r.height / 2),
            paint,
          );
        }
      }
      if (hintCell == i) {
        final guide = Paint()..color = Colors.amber.shade800..strokeWidth = r.width * .07;
        c.drawRect(r.deflate(2), Paint()..color = guide.color..style = PaintingStyle.stroke..strokeWidth = 3);
        for (int d = 0; d < 4; d++) {
          if ((solvedPipes[level][i] & (1 << d)) == 0) continue;
          final (x, y) = directions[d];
          c.drawLine(r.center, r.center + Offset(x*r.width/2, y*r.height/2), guide);
        }
      }
      if (i == 0 || [1, 2, 4, 8].contains(pipes[i])) {
        c.drawCircle(
          r.center,
          r.width * .2,
          Paint()..color = i == 0 ? Colors.blue : Colors.green,
        );
        caption(c, r, i == 0 ? '≈' : '✿', Colors.white);
      }
    }
  }
}
