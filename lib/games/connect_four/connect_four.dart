import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';
import '../arcade/int_board.dart';

const fourSpec = GameSpec(
  'connect_four',
  'Connect Four',
  '🔴',
  'Drop a disc into a column. Connect four in any direction.',
  {
    'Mode': [
      'Two players',
      'Easy computer',
      'Medium computer',
      'Hard computer',
    ],
    'Match': ['Casual', 'Best of three'],
    ...playerColourSettings,
  },
  Four.new,
);

class Four extends Session {
  Four(super.options, super.prefs) : super(id: 'connect_four');
  static const _matchHistoryKey = 'four_history';
  @override
  int get rows => 6;
  @override
  int get columns => 7;
  final board = IntBoard(6, 7), history = <int>[], wins = [0, 0];
  Set<int> line = {};
  int player = 1, fall = -1;
  double animation = 0;
  String round = '';
  bool _usedAdContinue = false;
  List<String> _historyBeforeResult = const [];
  bool get bot => mode != 'Two players';
  bool get canContinueAfterGameOver => bot && finished && !_usedAdContinue && (line.isEmpty || player == 2);
  String name(int p) =>
      p == 2 && bot ? 'Computer' : options['Player $p'] ?? 'Player $p';
  int slot(int col) {
    for (int i = 35 + col; i >= 0; i -= 7) {
      if (board[i] == 0) return i;
    }
    return -1;
  }

  List<int> get valid => [
    for (final c in [3, 2, 4, 1, 5, 0, 6])
      if (slot(c) >= 0) c,
  ];
  Set<int> winning(int i) {
    final p = board[i];
    final found = <int>{};
    for (final (dx, dy) in [(1, 0), (0, 1), (1, 1), (-1, 1)]) {
      final run = {i};
      for (final sign in [-1, 1]) {
        int x = i % 7 + dx * sign, y = i ~/ 7 + dy * sign;
        while (x >= 0 && x < 7 && y >= 0 && y < 6 && board.cells[y][x] == p) {
          run.add(y * 7 + x);
          x += dx * sign;
          y += dy * sign;
        }
      }
      if (run.length >= 4) found.addAll(run);
    }
    return found;
  }

  void place(int c) {
    final i = slot(c);
    if (i < 0) return;
    board[i] = player;
    history.add(i);
    fall = i;
    animation = .32;
    line = winning(i);
    if (line.isNotEmpty) {
      wins[player - 1]++;
      round = '${name(player)} wins';
    } else if (history.length == 42) {
      round = 'Draw';
    }
    if (round.isNotEmpty) {
      if (options['Match'] == 'Casual' || wins.contains(2)) {
        result = options['Match'] == 'Casual'
            ? round
            : '${name(player)} wins the series';
        _historyBeforeResult = prefs.getStringList(_matchHistoryKey) ?? [];
        prefs.setStringList(_matchHistoryKey, [
          result,
          ..._historyBeforeResult.take(9),
        ]);
      }
    } else {
      player = 3 - player;
    }
  }

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;

    if (line.isNotEmpty) wins[player - 1]--;
    prefs.setStringList(_matchHistoryKey, _historyBeforeResult);
    _usedAdContinue = true;
    round = '';
    result = '';
    line = {};
    _undoMoves(4);
  }

  void _undoMoves(int count) {
    while (count-- > 0 && history.isNotEmpty) {
      final cell = history.removeLast();
      player = board[cell];
      board[cell] = 0;
    }
    fall = -1;
    animation = 0;
  }

  int search(int turn, int depth, int alpha, int beta) {
    final moves = valid;
    if (moves.isEmpty) return 0;
    if (depth == 0) {
      int value = 0;
      for (var i = 0; i < 42; i++) {
        if (board[i] != 0) {
          value += (board[i] == turn ? 1 : -1) * (4 - (i % 7 - 3).abs());
        }
      }
      return value;
    }
    var best = -100000;
    for (final col in moves) {
      final i = slot(col);
      board[i] = turn;
      final score = winning(i).isNotEmpty
          ? 10000 + depth
          : -search(3 - turn, depth - 1, -beta, -alpha);
      board[i] = 0;
      best = max(best, score);
      alpha = max(alpha, score);
      if (alpha >= beta) break;
    }
    return best;
  }

  int choose() {
    final choices = valid;
    if (mode == 'Easy computer') return choices[random.nextInt(choices.length)];
    for (final p in [2, 1]) {
      for (final c in choices) {
        final i = slot(c);
        board[i] = p;
        final win = winning(i).isNotEmpty;
        board[i] = 0;
        if (win) return c;
      }
    }
    if (mode == 'Medium computer') {
      return choices[random.nextInt(choices.length)];
    }
    int best = -100000, pick = choices.first;
    for (final c in choices) {
      final i = slot(c);
      board[i] = 2;
      final val = -search(1, 4, -100000, -best);
      board[i] = 0;
      if (val > best) {
        best = val;
        pick = c;
      }
    }
    return pick;
  }

  @override
  void up(Offset p, Offset d) {
    if (round.isEmpty && animation == 0 && (!bot || player == 1)) {
      place(cell(p) % 7);
    }
  }

  @override
  bool get continuous => animation > 0 || (bot && player == 2 && round.isEmpty);
  @override
  void tick(double dt) {
    animation = max(0, animation - dt);
    if (bot && round.isEmpty && player == 2 && animation == 0) place(choose());
  }

  @override
  String get status => round.isEmpty
      ? '${name(player)} to drop   ·   ${wins.join(" – ")}'
      : '${name(1)} ${wins[0]}   ·   ${name(2)} ${wins[1]}';
  @override
  String get roundResult => finished ? result : round;
  @override
  String get detail {
    final recent = finished
        ? _historyBeforeResult
        : prefs.getStringList(_matchHistoryKey) ?? [];
    return recent.isEmpty
        ? ''
        : 'Recent matches: ${recent.take(3).join(' · ')}';
  }

  @override
  List<(String, VoidCallback)> get actions => [
    if (round.isNotEmpty && !finished)
      (
        'Next round',
        () {
          board.clear();
          history.clear();
          line = {};
          fall = -1;
          animation = 0;
          round = '';
          player = 1;
        },
      ),
    if (options['Match'] == 'Casual' && history.isNotEmpty && !finished)
      ('Undo', () => _undoMoves(bot && player == 1 ? 2 : 1)),
  ];
  @override
  void draw(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xff263d65));
    for (var i = 0; i < 42; i++) {
      final r = tile(i, s);
      c.drawCircle(
        r.center,
        r.width * .42,
        Paint()..color = const Color(0xffe3e8f2),
      );
      if (board[i] == 0) continue;
      final pos =
          r.center -
          Offset(0, i == fall && !finished ? animation / .32 * r.center.dy : 0);

      c.drawCircle(
        pos,
        r.width * .39,
        Paint()..color = playerColour(options, board[i]),
      );
      if (line.contains(i)) {
        c.drawCircle(
          pos,
          r.width * .41,
          Paint()
            ..color = Colors.amber.withValues(alpha: .55)
            ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 5),
        );
      }
      if (line.contains(i)) {
        c.drawCircle(
          pos,
          r.width * .32,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = Colors.white,
        );
      }
    }
  }
}
