import 'package:flutter/material.dart';
import '../arcade/session.dart';
import '../arcade/level_session.dart';
import 'levels.dart';

const jumpGardenSpec = GameSpec(
  'jump_garden',
  'Jump Garden',
  '🌱',
  'Tap a peg, then jump over one neighbour into an empty hole. Leave one peg.',
  {
    'Mode': ["Classic"],
  },
  JumpGarden.new,
);

class JumpGarden extends LevelSession {
  JumpGarden(super.options, super.prefs) : super(id: 'jump_garden') {
    reset();
  }
  @override
  int get columns => 4 + level ~/ 5;
  late Set<int> pegs;
  int? selected;
  final history = <(int, int, int)>[];
  @override
  void reset() {
    pegs = levels[level].toSet();
    history.clear();
    selected = null;
  }

  bool jump(int a, int b) {
    if (!pegs.contains(a) ||
        pegs.contains(b) ||
        distance(a, b) != 2 ||
        (a % columns != b % columns && a ~/ columns != b ~/ columns)) {
      return false;
    }
    final mid = (a + b) ~/ 2;
    if (!pegs.contains(mid)) return false;
    pegs.removeAll([a, mid]);
    pegs.add(b);
    history.add((a, mid, b));
    selected = null;
    moves++;
    if (pegs.length == 1) complete();
    return true;
  }

  @override
  void up(Offset p, Offset d) {
    final i = cell(p);
    if (pegs.contains(i)) {
      selected = i;
    } else if (selected != null) {
      jump(selected!, i);
    }
  }

  @override
  List<(String, VoidCallback)> get actions => [
    ...super.actions,
    if (history.isNotEmpty && !finished)
      (
        'Undo',
        () {
          final (a, mid, b) = history.removeLast();
          pegs.remove(b);
          pegs.addAll([a, mid]);
          moves--;
          selected = a;
        },
      ),
  ];
  @override
  void draw(Canvas c, Size s) {
    grid(
      c,
      s,
      (i) => selected == i ? Colors.amber.shade200 : const Color(0xffe2ebd9),
    );
    for (int i = 0; i < columns * columns; i++) {
      final r = tile(i, s);
      c.drawCircle(
        r.center,
        r.width * (pegs.contains(i) ? .31 : .12),
        Paint()..color = pegs.contains(i) ? palette[0] : Colors.brown.shade300,
      );
    }
  }
}
