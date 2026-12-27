import 'package:flutter/material.dart';
import '../arcade/session.dart';

const minesSpec = GameSpec(
  'mines',
  'Minesweeper',
  '🚩',
  'Tap to reveal safe cells. Hold to flag a suspected mine.',
  {
    'Mode': ['Easy', 'Medium', 'Hard', 'Custom'],
  },
  Mines.new,
  custom: true,
);

class Mines extends Session with SavedRound {
  @override
  RoundData snapshot() => {
    'columns': columns,
    'bombs': bombs.toList(),
    'open': open.toList(),
    'flags': flags.toList(),
    'flagMode': flagMode,
    'continued': _usedAdContinue,
    'time': time,
  };

  @override
  void restoreSnapshot(RoundData data) {
    final size = rows * columns;
    // Hard saves from before the portrait layout used 30 columns. Rotate
    // all three sets together to preserve each revealed cell's neighbours.
    final savedColumns = data['columns'] ?? (mode == 'Hard' ? rows : columns);
    final rotate = mode == 'Hard' && savedColumns == rows;
    requireSave(savedColumns == columns || rotate);
    Iterable<int> cells(String key) {
      final indices = savedInts(data[key], max: size - 1);
      if (!rotate) return indices;
      return indices.map((i) => (i % rows) * columns + (columns - 1 - i ~/ rows));
    }

    bombs.addAll(cells('bombs'));
    open.addAll(cells('open'));
    flags.addAll(cells('flags'));
    started = bombs.isNotEmpty;
    requireSave((started ? bombs.length == count : open.isEmpty) &&
        open.length < size - count && !open.any(bombs.contains) && !open.any(flags.contains));
    flagMode = data['flagMode'] as bool;
    _usedAdContinue = data['continued'] as bool;
    time = savedTime(data['time']);
  }

  Mines(super.options, super.prefs) : super(id: 'mines');
  static const _mineHit = 'Mine hit';
  int custom(String key, int fallback, int max) =>
      (int.tryParse(options[key] ?? '') ?? fallback).clamp(1, max);
  @override
  int get rows => switch (mode) {
    'Custom' => custom('Rows', 9, 40),
    'Easy' => 9,
    'Hard' => 30,
    _ => 16,
  };
  @override
  int get columns => switch (mode) {
    'Custom' => custom('Columns', 9, 40),
    'Hard' => 16,
    _ => rows,
  };
  int get count => mode == 'Custom'
      ? custom('Mines', 10, 1600).clamp(0, rows * columns - 1)
      : mode == 'Easy'
      ? 10
      : mode == 'Hard'
      ? 99
      : 40;
  @override
  bool get zoom => true;
  final bombs = <int>{}, open = <int>{}, flags = <int>{};
  bool started = false, flagMode = false;
  bool _usedAdContinue = false;
  bool get canContinueAfterGameOver => result == _mineHit && !_usedAdContinue;
  double time = 0;
  Iterable<int> around(int i) sync* {
    for (int dy = -1; dy <= 1; dy++) {
      for (int dx = -1; dx <= 1; dx++) {
        final x = i % columns + dx, y = i ~/ columns + dy;
        if ((dx != 0 || dy != 0) &&
            x >= 0 &&
            x < columns &&
            y >= 0 &&
            y < rows) {
          yield y * columns + x;
        }
      }
    }
  }

  void reveal(int i) {
    if (flags.contains(i) || open.contains(i) || finished) return;
    if (!started) {
      final choices = [
        for (int j = 0; j < rows * columns; j++)
          if (j != i) j,
      ]..shuffle(random);
      bombs.addAll(choices.take(count));
      started = true;
    }
    if (bombs.contains(i)) {
      result = _mineHit;
      return;
    }
    final queue = [i];
    while (queue.isNotEmpty) {
      final k = queue.removeLast();
      if (flags.contains(k) || !open.add(k)) continue;
      if (!around(k).any(bombs.contains)) {
        queue.addAll(around(k).where((v) => !open.contains(v)));
      }
    }
    if (open.length == rows * columns - count) {
      result = 'Field cleared!';
      record(time.ceil().clamp(1, 999999), lowest: true);
    }
  }

  void flag(int i) {
    if (!open.contains(i) && !flags.remove(i)) flags.add(i);
  }

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;
    // The losing tap never changed the mine layout or revealed cells.
    _usedAdContinue = true;
    result = '';
  }

  @override
  void hold(Offset p) => flag(cell(p));
  @override
  void up(Offset p, Offset d) {
    if (d.distance > .04) return;
    if (flagMode) {
      flag(cell(p));
    } else {
      reveal(cell(p));
    }
  }

  @override
  List<(String, VoidCallback)> get actions => finished
      ? []
      : [
          (flagMode ? 'Flag mode ✓' : 'Flag mode', () => flagMode = !flagMode),
          (
            'Hint',
            () {
              final choices = [
                for (var i = 0; i < rows * columns; i++)
                  if (!open.contains(i) && !bombs.contains(i)) i,
              ]..shuffle(random);
              if (choices.isNotEmpty) {
                flags.remove(choices.first);
                reveal(choices.first);
              }
            },
          ),
        ];
  @override
  bool get needsTick => started;
  @override
  void tick(double dt) {
    if (started) time += dt;
  }

  @override
  String get status =>
      '⚑ ${count - flags.length}    ·    ${time.floor()} s    ·    Best ${best == 0 ? '—' : best} s';
  @override
  void draw(Canvas c, Size s) => grid(
    c,
    s,
    (i) => finished && bombs.contains(i)
        ? Colors.red.shade700
        : open.contains(i)
        ? const Color(0xffe5eced)
        : const Color(0xff466783),
    ink: const Color(0xff20354b),
    inset: .5,
    label: (i) {
      if (finished && bombs.contains(i)) return '✹';
      if (flags.contains(i)) return '🚩';
      if (!open.contains(i)) return '';
      final n = around(i).where(bombs.contains).length;
      return n == 0 ? '' : '$n';
    },
  );
}
