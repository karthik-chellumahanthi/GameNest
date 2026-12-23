import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const reversiSpec = GameSpec(
  'reversi',
  'Reversi',
  '⚫',
  'Outflank your opponent across the 8×8 board to flip their discs to your colour.',
  {
    'Mode': ['Two players', 'Easy computer', 'Hard computer'],
    ...playerColourSettings,
  },
  Reversi.new,
);

class _ReversiUndo {
  _ReversiUndo(this.board, this.turn, this.lastMove, this.passMessage);

  final List<int> board;
  final int turn;
  final int? lastMove;
  final String passMessage;
}

class Reversi extends Session with RewardedContinue, SavedRound {
  @override
  RoundData snapshot() => {
    'positions': [
      for (final s in _undo) [s.board, s.turn, s.lastMove, s.passMessage],
      [_board, _turn, _lastMove, _passMessage],
    ],
  };

  @override
  void restoreSnapshot(RoundData data) {
    for (final s in data['positions'] as List) {
      _undo.add(_ReversiUndo(
        savedInts(s[0], length: 64, max: 2),
        savedInt(s[1], min: 1, max: 2),
        s[2] == null ? null : savedInt(s[2], max: 63), s[3] as String,
      ));
    }
    _restore(_undo.removeLast());
  }

  Reversi(super.options, super.prefs) : super(id: 'reversi') {
    replay();
  }

  static const int _n = 8;
  static const _flipDuration = .22;

  static const List<List<int>> _weights = [
    [120, -20, 20, 5, 5, 20, -20, 120],
    [-20, -40, -5, -5, -5, -5, -40, -20],
    [20, -5, 15, 3, 3, 15, -5, 20],
    [5, -5, 3, 3, 3, 3, -5, 5],
    [5, -5, 3, 3, 3, 3, -5, 5],
    [20, -5, 15, 3, 3, 15, -5, 20],
    [-20, -40, -5, -5, -5, -5, -40, -20],
    [120, -20, 20, 5, 5, 20, -20, 120],
  ];

  final List<int> _board = List.filled(_n * _n, 0);
  final List<_ReversiUndo> _undo = [];

  int _turn = 1;
  int? _lastMove;
  String _passMessage = '';
  double _botDelay = 0.0;
  Set<int> _recentFlips = {};
  double _flipAnim = 0.0;

  int get _rewindIndex => humanRewindIndex(_undo, (move) => move.turn);

  @override
  bool get eligibleForContinue {
    final (human, computer) = _counts(_board);
    return _vsComputer && human <= computer && _rewindIndex >= 0;
  }

  @override
  String get continueDescription => 'Rewind up to two placements per side and play your turn again.';

  @override
  void restoreForContinue() {
    final index = _rewindIndex;
    _restore(_undo[index]);
    _undo.removeRange(index, _undo.length);
    _botDelay = 0;
  }

  bool get _vsComputer => mode != 'Two players';
  bool get _isHard => mode == 'Hard computer';
  bool get _isBotTurn => _vsComputer && _turn == 2 && !finished;

  @override
  int get columns => _n;

  @override
  bool get continuous => !finished && _flipAnim > 0;

  @override
  bool get needsTick => _isBotTurn || continuous;

  String _playerName(int player) {
    if (_vsComputer && player == 2) return 'Computer';
    final custom = options['Player $player']?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return 'Player $player';
  }

  @override
  String get status {
    if (_isBotTurn) return 'Computer thinking…';
    if (_passMessage.isNotEmpty) return _passMessage;
    return '${_playerName(_turn)}\'s turn';
  }

  @override
  String get detail {
    final (p1, p2) = _counts(_board);
    return '${_playerName(1)} $p1 · ${_playerName(2)} $p2';
  }

  @override
  List<(String, VoidCallback)> get actions => [
        ('Undo', undo),
      ];

  int get turn => _turn;
  List<int> get boardSnapshot => List.unmodifiable(_board);

  /// Loads a fixed board for deterministic tests.
  void loadTestBoard(List<int> board, {int turn = 1}) {
    assert(board.length == _n * _n);
    for (int i = 0; i < _n * _n; i++) {
      _board[i] = board[i];
    }
    _turn = turn;
    _lastMove = null;
    _passMessage = '';
    _botDelay = 0.0;
    _recentFlips = {};
    _flipAnim = 0.0;
    _undo.clear();
    result = '';
  }

  @override
  void replay() {
    resetContinue();
    _board.fillRange(0, _board.length, 0);
    _board[3 * _n + 3] = 2;
    _board[3 * _n + 4] = 1;
    _board[4 * _n + 3] = 1;
    _board[4 * _n + 4] = 2;
    _turn = 1;
    _lastMove = null;
    _passMessage = '';
    _botDelay = 0.0;
    _recentFlips = {};
    _flipAnim = 0.0;
    _undo.clear();
    result = '';
  }

  void undo() {
    if (finished || _undo.isEmpty) return;
    _botDelay = 0.0;
    if (_vsComputer) {
      while (_undo.isNotEmpty) {
        final snap = _undo.removeLast();
        _restore(snap);
        if (snap.turn == 1) break;
      }
    } else {
      _restore(_undo.removeLast());
    }
  }

  void _restore(_ReversiUndo snap) {
    for (int i = 0; i < _n * _n; i++) {
      _board[i] = snap.board[i];
    }
    _turn = snap.turn;
    _lastMove = snap.lastMove;
    _passMessage = snap.passMessage;
    _recentFlips.clear();
    _flipAnim = 0;
  }

  (int, int) _counts(List<int> board) {
    int p1 = 0;
    int p2 = 0;
    for (final v in board) {
      if (v == 1) p1++;
      if (v == 2) p2++;
    }
    return (p1, p2);
  }

  List<int> _flipsForMove(List<int> board, int idx, int player) {
    if (idx < 0 || idx >= _n * _n || board[idx] != 0) return const [];
    final r = idx ~/ _n;
    final c = idx % _n;
    final opp = 3 - player;
    final flips = <int>[];

    for (int dr = -1; dr <= 1; dr++) {
      for (int dc = -1; dc <= 1; dc++) {
        if (dr == 0 && dc == 0) continue;
        final ray = <int>[];
        int nr = r + dr;
        int nc = c + dc;
        while (nr >= 0 && nr < _n && nc >= 0 && nc < _n) {
          final cellIdx = nr * _n + nc;
          final val = board[cellIdx];
          if (val == opp) {
            ray.add(cellIdx);
          } else if (val == player) {
            flips.addAll(ray);
            break;
          } else {
            break;
          }
          nr += dr;
          nc += dc;
        }
      }
    }
    return flips;
  }

  /// Returns map of `cellIndex -> flippedCells` for [player].
  Map<int, List<int>> legalMovesFor(List<int> board, int player) {
    final moves = <int, List<int>>{};
    for (int i = 0; i < _n * _n; i++) {
      if (board[i] != 0) continue;
      final flips = _flipsForMove(board, i, player);
      if (flips.isNotEmpty) {
        moves[i] = flips;
      }
    }
    return moves;
  }

  /// Plays disc for current player at [idx]. Returns number of flipped discs, or 0 if illegal.
  int playCell(int idx) {
    if (finished) return 0;
    final flips = _flipsForMove(_board, idx, _turn);
    if (flips.isEmpty) return 0;

    _undo.add(
      _ReversiUndo(
        List<int>.from(_board),
        _turn,
        _lastMove,
        _passMessage,
      ),
    );

    _board[idx] = _turn;
    for (final f in flips) {
      _board[f] = _turn;
    }
    _lastMove = idx;
    _recentFlips = flips.toSet();
    _flipAnim = _flipDuration;
    _passMessage = '';

    _advanceTurn();
    return flips.length;
  }

  void _advanceTurn() {
    final opp = 3 - _turn;
    if (legalMovesFor(_board, opp).isNotEmpty) {
      _turn = opp;
      if (_isBotTurn) _botDelay = 0.32;
      return;
    }
    if (legalMovesFor(_board, _turn).isNotEmpty) {
      _passMessage = '${_playerName(opp)} passed · ${_playerName(_turn)}\'s turn';
      if (_isBotTurn) _botDelay = 0.38;
      return;
    }

    // Neither player has a move -> game over
    final (p1, p2) = _counts(_board);
    if (p1 > p2) {
      result = '${_playerName(1)} wins $p1–$p2!';
      if (_vsComputer) record(p1);
    } else if (p2 > p1) {
      result = '${_playerName(2)} wins $p2–$p1!';
    } else {
      result = 'Draw $p1–$p2!';
    }
  }

  @override
  void tick(double dt) {
    if (_flipAnim > 0) {
      _flipAnim = max(0.0, _flipAnim - dt);
      if (_flipAnim == 0) _recentFlips = {};
    }
    if (!_isBotTurn) return;
    _botDelay -= dt;
    if (_botDelay > 0) return;

    final move = _pickBotMove();
    if (move >= 0) {
      playCell(move);
    }
  }

  int _pickBotMove() {
    final moves = legalMovesFor(_board, 2);
    if (moves.isEmpty) return -1;
    final keys = moves.keys.toList();
    if (!_isHard) {
      // Easy bot picks mostly greedy flip count with some randomness
      keys.sort((a, b) => moves[b]!.length.compareTo(moves[a]!.length));
      if (random.nextDouble() < 0.55) return keys.first;
      return keys[random.nextInt(keys.length)];
    }

    int empties = 0;
    for (final v in _board) {
      if (v == 0) empties++;
    }
    final depth = empties <= 10 ? empties : 4;

    int bestScore = -999999;
    final bestMoves = <int>[];
    for (final cell in keys) {
      final copy = List<int>.from(_board);
      copy[cell] = 2;
      for (final f in moves[cell]!) {
        copy[f] = 2;
      }
      final val = -_negamax(copy, 1, depth - 1, -999999, 999999, false);
      if (val > bestScore) {
        bestScore = val;
        bestMoves
          ..clear()
          ..add(cell);
      } else if (val == bestScore) {
        bestMoves.add(cell);
      }
    }
    return bestMoves[random.nextInt(bestMoves.length)];
  }

  int _negamax(
    List<int> board,
    int player,
    int depth,
    int alpha,
    int beta,
    bool prevPassed,
  ) {
    final moves = legalMovesFor(board, player);
    if (moves.isEmpty) {
      if (prevPassed) {
        final (p1, p2) = _counts(board);
        final diff = player == 1 ? p1 - p2 : p2 - p1;
        return diff * 1000;
      }
      return -_negamax(board, 3 - player, depth, -beta, -alpha, true);
    }
    if (depth <= 0) {
      return _evaluate(board, player);
    }

    int best = -999999;
    // Order corner moves first for stronger alpha-beta cutoffs
    final ordered = moves.keys.toList()
      ..sort(
        (a, b) => _weights[b ~/ _n][b % _n].compareTo(_weights[a ~/ _n][a % _n]),
      );

    for (final cell in ordered) {
      final next = List<int>.from(board);
      next[cell] = player;
      for (final f in moves[cell]!) {
        next[f] = player;
      }
      final val = -_negamax(next, 3 - player, depth - 1, -beta, -alpha, false);
      if (val > best) best = val;
      if (best > alpha) alpha = best;
      if (alpha >= beta) break;
    }
    return best;
  }

  int _evaluate(List<int> board, int povPlayer) {
    int empties = 0;
    int pos = 0;
    int p1 = 0;
    int p2 = 0;
    for (int i = 0; i < _n * _n; i++) {
      final v = board[i];
      if (v == 0) {
        empties++;
        continue;
      }
      final r = i ~/ _n;
      final c = i % _n;
      if (v == 1) {
        p1++;
        pos += _weights[r][c];
      } else {
        p2++;
        pos -= _weights[r][c];
      }
    }
    if (empties == 0) {
      final diff = p1 - p2;
      return povPlayer == 1 ? diff * 1000 : -diff * 1000;
    }
    final mobility = legalMovesFor(board, 1).length - legalMovesFor(board, 2).length;
    final total = pos + mobility * 6 + (empties < 14 ? (p1 - p2) * 8 : 0);
    return povPlayer == 1 ? total : -total;
  }

  @override
  void down(Offset p) {
    if (finished || _isBotTurn) return;
    playCell(cell(p));
  }

  @override
  void draw(Canvas c, Size s) {
    final c1 = playerColour(options, 1);
    final c2 = playerColour(options, 2);
    final cellSpan = s.width / _n;

    // Felt green board
    for (int i = 0; i < _n * _n; i++) {
      final r = i ~/ _n;
      final col = i % _n;
      final rect = tile(i, s);
      c.drawRect(
        rect,
        Paint()
          ..color = (r + col).isEven
              ? const Color(0xFF1B6B46)
              : const Color(0xFF175D3C),
      );
      c.drawRect(
        rect,
        Paint()
          ..color = const Color(0xFF0E3F28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }

    // 4 traditional Othello calibration dots
    for (final ptGrid in const [
      Offset(2, 2),
      Offset(6, 2),
      Offset(2, 6),
      Offset(6, 6),
    ]) {
      c.drawCircle(
        Offset(ptGrid.dx * cellSpan, ptGrid.dy * cellSpan),
        cellSpan * 0.08,
        Paint()..color = const Color(0xFF0A2E1D),
      );
    }

    // Legal move hints for active human turn
    if (!finished && !_isBotTurn) {
      final legal = legalMovesFor(_board, _turn);
      final dotColor = (_turn == 1 ? c1 : c2).withValues(alpha: 0.45);
      for (final idx in legal.keys) {
        final ct = center(idx);
        c.drawCircle(
          Offset(ct.dx * s.width, ct.dy * s.height),
          cellSpan * 0.14,
          Paint()..color = dotColor,
        );
      }
    }

    // Draw discs
    for (int i = 0; i < _n * _n; i++) {
      final v = _board[i];
      if (v == 0) continue;
      final ct = center(i);
      final pt = Offset(ct.dx * s.width, ct.dy * s.height);
      final pulse = continuous && _recentFlips.contains(i)
          ? sin(pi * _flipAnim / _flipDuration)
          : 0.0;
      final rad = cellSpan * (.37 + .04 * pulse);
      final color = v == 1 ? c1 : c2;

      c.drawCircle(
        pt + Offset(0, rad * 0.08),
        rad,
        Paint()..color = Colors.black.withValues(alpha: 0.32),
      );
      c.drawCircle(pt, rad, Paint()..color = color);
      c.drawCircle(
        pt - Offset(rad * 0.22, rad * 0.22),
        rad * 0.2,
        Paint()..color = Colors.white.withValues(alpha: 0.28),
      );

      if (i == _lastMove) {
        c.drawCircle(
          pt,
          rad * 0.22,
          Paint()..color = Colors.white.withValues(alpha: 0.85),
        );
      }
    }
  }
}

