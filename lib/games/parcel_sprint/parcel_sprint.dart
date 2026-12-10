import 'package:flutter/material.dart';
import '../arcade/session.dart';
import '../arcade/level_session.dart';
import 'levels.dart';

const parcelSprintSpec = GameSpec(
  'parcel_sprint',
  'Parcel Sprint',
  '📦',
  'Swipe to collect numbered parcels in order. Return each to the depot. A pickup square closes for three moves after you leave.',
  {
    'Mode': ["Classic"],
  },
  ParcelSprint.new,
);

class ParcelSprint extends LevelSession with RewardedContinue {
  ParcelSprint(super.options, super.prefs) : super(id: 'parcel_sprint') {
    reset();
  }
  @override
  int get levelCount => levels.length;
  @override
  int get columns => 4 + (level ~/ 5).clamp(0, 2);
  @override
  bool get eligibleForContinue => !levelComplete && moves >= budget;

  @override
  String get continueDescription => 'Get 5 more steps on this delivery.';

  @override
  void restoreForContinue() => budget += 5;

  late int player, depot, budget;
  late Set<int> walls;
  late List<int> targets;
  int stage = 0, lock = 0, lockedCell = -1;
  @override
  void reset() {
    resetContinue();
    final data = levels[level];
    player = data[0] as int;
    depot = data[1] as int;
    walls = (data[2] as List<int>).toSet();
    targets = data[3] as List<int>;
    budget = data[4] as int;
    stage = 0;
    lock = 0;
    lockedCell = -1;
  }

  void walk(int to) {
    if (finished ||
        distance(player, to) != 1 ||
        walls.contains(to) ||
        (lock > 0 && to == lockedCell)) {
      return;
    }
    player = to;
    moves++;
    if (lock > 0) lock--;
    if (stage.isEven && to == targets[stage ~/ 2]) {
      stage++;
      lock = 3;
      lockedCell = to;
    } else if (stage.isOdd && to == depot) {
      stage++;
    }
    if (stage == targets.length * 2) {
      complete();
    } else if (moves == budget) {
      result = 'Out of moves';
    }
  }

  @override
  String get detail =>
      'Steps left ${budget - moves}${finished
          ? ''
          : stage.isOdd
          ? '   ·   Return to depot ⚑'
          : '   ·   Collect parcel ${stage ~/ 2 + 1}'}';
  @override
  void up(Offset p, Offset d) {
    final dir = swipe(d);
    if (dir != null) {
      final to = destination(player, dir.$1, dir.$2);
      if (to != null) walk(to);
    }
  }

  @override
  void draw(Canvas c, Size s) => grid(
    c,
    s,
    (i) => walls.contains(i)
        ? Colors.blueGrey.shade800
        : i == lockedCell && lock > 0
        ? Colors.red.shade200
        : i == depot
        ? palette[0]
        : Colors.blueGrey.shade100,
    ink: Colors.black87,
    label: (i) {
      if (i == player) return '◆';
      if (i == depot) return '⚑';
      if (i == lockedCell && lock > 0) return '×';
      final pos = targets.indexOf(i);
      return pos >= (stage + 1) ~/ 2 ? '${pos + 1}' : '';
    },
  );
}
