import 'dart:isolate';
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
  int get levelCount => levels.length;
  @override
  int get columns => 4 + (level ~/ 5).clamp(0, 2);
  late Set<int> pegs;
  int? selected;
  (int, int)? hintJump;
  bool deadEnd = false;
  @override
  bool get canOfferHint => !deadEnd;
  @override
  String get detail => deadEnd ? 'Use Undo to return to a solvable position.'
      : hintJump == null ? '' : 'Jump from the gold peg to the blue hole.';

  Future<(int, int)?> findHint() {
    final n = columns;
    final board = pegs.fold(0, (bits, i) => bits | (1 << i));
    return Isolate.run(() => _winningJump(n, board));
  }
  final history = <(int, int, int)>[];
  @override
  void reset() {
    pegs = levels[level].toSet();
    history.clear();
    deadEnd = false;
    hintJump = null;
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
    deadEnd = false;
    hintJump = null;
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
    ('Hint', () => selected = hintJump?.$1),
    if (history.isNotEmpty && !finished)
      (
        'Undo',
        () {
          final (a, mid, b) = history.removeLast();
          deadEnd = false;
          hintJump = null;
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
      (i) => hintJump?.$2 == i ? Colors.lightBlue.shade200 : selected == i || hintJump?.$1 == i ? Colors.amber.shade200 : const Color(0xffe2ebd9),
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

(int, int)? _winningJump(int n, int board) {
  final jumps = <(int, int, int, int)>[];
  for (int a = 0; a < n*n; a++) {
    for (final (dx,dy) in [(1,0),(-1,0),(0,1),(0,-1)]) {
      final x = a%n + 2*dx, y = a~/n + 2*dy;
      if (x<0 || x>=n || y<0 || y>=n) continue;
      final b = y*n+x;
      jumps.add((a,b,(1<<a) | (1<<((a+b)~/2)),1<<b));
    }
  }
  final seen = <int>{};
  (int,int)? search(int state) {
    if (!seen.add(state)) return null;
    for (final (a,b,occupied,landing) in jumps) {
      if ((state & (occupied | landing)) != occupied) continue;
      final next = state ^ occupied ^ landing;
      if ((next & (next-1)) == 0 || search(next) != null) return (a,b);
    }
    return null;
  }
  return search(board);
}
