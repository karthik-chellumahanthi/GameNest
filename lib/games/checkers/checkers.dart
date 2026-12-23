import 'dart:math';
import 'package:flutter/material.dart';
import '../arcade/session.dart';

const checkersSpec = GameSpec(
  'checkers',
  'Checkers',
  '🏁',
  'Diagonal captures, mandatory multi-jump chains, and King promotions.',
  {
    'Mode': ['Two players', 'Easy computer', 'Hard computer'],
    ...playerColourSettings,
  },
  Checkers.new,
);

class CheckersMove {
  const CheckersMove(this.path, this.captured);

  final List<int> path;
  final List<int> captured;

  int get from => path.first;
  int get to => path.last;
  bool get isCapture => captured.isNotEmpty;
}

class _CheckersUndo {
  _CheckersUndo(
    this.board,
    this.turn,
    this.quietMoves,
    this.forcedCell,
  );

  final List<int> board;
  final int turn;
  final int quietMoves;
  final int? forcedCell;
}

class Checkers extends Session with RewardedContinue, SavedRound {
  @override
  RoundData snapshot() => {
    'positions': [
      for (final s in _undo) [s.board, s.turn, s.quietMoves, s.forcedCell],
      [_board, _turn, _quietMoves, _forcedChainCell],
    ],
    'from': _lastFrom, 'to': _lastTo,
  };

  @override
  void restoreSnapshot(RoundData data) {
    int? cellIndex(dynamic i) => i == null ? null : savedInt(i, max: 63);
    for (final s in data['positions'] as List) {
      _undo.add(_CheckersUndo(
        savedInts(s[0], length: 64, min: -2, max: 2),
        savedInt(s[1], min: 1, max: 2), savedInt(s[2]), cellIndex(s[3]),
      ));
    }
    _restore(_undo.removeLast());
    _selected = _forcedChainCell;
    _lastFrom = cellIndex(data['from']);
    _lastTo = cellIndex(data['to']);
  }

  Checkers(super.options, super.prefs) : super(id: 'checkers') {
    replay();
  }

  static const int _n = 8;

  // Board encoding: 0 empty, 1 P1 man, 2 P1 king, -1 P2 man, -2 P2 king
  final List<int> _board = List.filled(_n * _n, 0);
  final List<_CheckersUndo> _undo = [];

  int _turn = 1; // 1 or 2
  int? _selected;
  int? _forcedChainCell;
  int _quietMoves = 0;
  double _botDelay = 0.0;
  int? _lastFrom;
  int? _lastTo;

  bool _humanWon = false;
  int get _rewindIndex => humanRewindIndex(
    _undo, (move) => move.forcedCell == null ? move.turn : 0,
  );

  @override
  bool get eligibleForContinue => _vsComputer && !_humanWon && _rewindIndex >= 0;

  @override
  String get continueDescription => 'Rewind up to two turns per side and play your turn again.';

  @override
  void restoreForContinue() {
    final index = _rewindIndex;
    _restore(_undo[index]);
    _undo.removeRange(index, _undo.length);
    _selected = _lastFrom = _lastTo = null;
    _botDelay = 0;
  }

  bool get _vsComputer => mode != 'Two players';
  bool get _isHard => mode == 'Hard computer';
  bool get _isBotTurn => _vsComputer && _turn == 2 && !finished;

  @override
  int get columns => _n;

  @override
  bool get needsTick => _isBotTurn;

  String _playerName(int player) {
    if (_vsComputer && player == 2) return 'Computer';
    final custom = options['Player $player']?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return 'Player $player';
  }

  @override
  String get status {
    if (_isBotTurn) return 'Computer thinking…';
    if (_forcedChainCell != null) {
      return '${_playerName(_turn)} · Jump again!';
    }
    return '${_playerName(_turn)}\'s turn';
  }

  @override
  String get detail {
    int p1 = 0;
    int p2 = 0;
    for (final v in _board) {
      if (v > 0) p1++;
      if (v < 0) p2++;
    }
    return '${_playerName(1)} $p1 · ${_playerName(2)} $p2';
  }

  @override
  List<(String, VoidCallback)> get actions => [
        ('Undo', undo),
      ];

  int get turn => _turn;
  int? get forcedChainCell => _forcedChainCell;
  List<int> get boardSnapshot => List.unmodifiable(_board);

  /// Loads a deterministic board matrix (`0`, `1`, `2`, `-1`, `-2`) for tests.
  void loadTestBoard(List<int> board, {int turn = 1}) {
    assert(board.length == _n * _n);
    for (int i = 0; i < _n * _n; i++) {
      _board[i] = board[i];
    }
    _turn = turn;
    _selected = null;
    _forcedChainCell = null;
    _quietMoves = 0;
    _undo.clear();
    _lastFrom = null;
    _lastTo = null;
    _botDelay = 0.0;
    result = '';
  }

  @override
  void replay() {
    resetContinue();
    _board.fillRange(0, _board.length, 0);
    for (int r = 0; r < _n; r++) {
      for (int c = 0; c < _n; c++) {
        if ((r + c).isOdd) {
          if (r < 3) {
            _board[r * _n + c] = -1;
          } else if (r >= 5) {
            _board[r * _n + c] = 1;
          }
        }
      }
    }
    _turn = 1;
    _selected = null;
    _forcedChainCell = null;
    _quietMoves = 0;
    _undo.clear();
    _lastFrom = null;
    _lastTo = null;
    _botDelay = 0.0;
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
    _selected = _forcedChainCell;
  }

  void _restore(_CheckersUndo snap) {
    for (int i = 0; i < _n * _n; i++) {
      _board[i] = snap.board[i];
    }
    _turn = snap.turn;
    _quietMoves = snap.quietMoves;
    _forcedChainCell = snap.forcedCell;
  }

  int _owner(int val) => val > 0 ? 1 : (val < 0 ? 2 : 0);
  bool _isKing(int val) => val.abs() == 2;

  List<int> _moveDirs(int val) {
    if (_isKing(val)) return const [-1, 1];
    return val > 0 ? const [-1] : const [1];
  }

  /// Immediate single-step / single-jump options used for interactive tapping.
  List<(int to, int? captured)> _immediateMovesForCell(
    List<int> board,
    int idx, {
    required bool capturesOnly,
  }) {
    final val = board[idx];
    if (val == 0) return const [];
    final r = idx ~/ _n;
    final c = idx % _n;
    final me = _owner(val);
    final dirs = _moveDirs(val);
    final caps = <(int, int?)>[];
    final steps = <(int, int?)>[];

    for (final dr in dirs) {
      for (final dc in const [-1, 1]) {
        final nr = r + dr;
        final nc = c + dc;
        if (nr < 0 || nr >= _n || nc < 0 || nc >= _n) continue;
        final nIdx = nr * _n + nc;
        final nVal = board[nIdx];
        if (nVal == 0) {
          if (!capturesOnly) steps.add((nIdx, null));
        } else if (_owner(nVal) != me) {
          final jr = nr + dr;
          final jc = nc + dc;
          if (jr >= 0 && jr < _n && jc >= 0 && jc < _n) {
            final jIdx = jr * _n + jc;
            if (board[jIdx] == 0) {
              caps.add((jIdx, nIdx));
            }
          }
        }
      }
    }
    return caps.isNotEmpty || capturesOnly ? caps : steps;
  }

  bool _playerHasCapture(List<int> board, int player) {
    for (int i = 0; i < _n * _n; i++) {
      if (_owner(board[i]) == player &&
          _immediateMovesForCell(board, i, capturesOnly: true).isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  /// Full complete-turn legal moves (multi-jumps expanded cleanly for AI & move checks).
  List<CheckersMove> legalMovesForPlayer(List<int> board, int player) {
    final captures = <CheckersMove>[];
    for (int i = 0; i < _n * _n; i++) {
      if (_owner(board[i]) != player) continue;
      _collectJumpChains(board, i, player, [i], [], captures);
    }
    if (captures.isNotEmpty) return captures;

    final steps = <CheckersMove>[];
    for (int i = 0; i < _n * _n; i++) {
      if (_owner(board[i]) != player) continue;
      for (final (to, _) in _immediateMovesForCell(board, i, capturesOnly: false)) {
        steps.add(CheckersMove([i, to], const []));
      }
    }
    return steps;
  }

  void _collectJumpChains(
    List<int> board,
    int pos,
    int player,
    List<int> path,
    List<int> captured,
    List<CheckersMove> out,
  ) {
    final val = board[pos];
    final r = pos ~/ _n;
    final c = pos % _n;
    final dirs = _moveDirs(val);
    bool extended = false;

    for (final dr in dirs) {
      for (final dc in const [-1, 1]) {
        final mr = r + dr;
        final mc = c + dc;
        final jr = r + 2 * dr;
        final jc = c + 2 * dc;
        if (jr < 0 || jr >= _n || jc < 0 || jc >= _n) continue;
        final mid = mr * _n + mc;
        final dst = jr * _n + jc;
        if (board[dst] != 0) continue;
        final midVal = board[mid];
        if (midVal == 0 || _owner(midVal) == player) continue;

        extended = true;
        final nextBoard = List<int>.from(board);
        nextBoard[pos] = 0;
        nextBoard[mid] = 0;
        final reachedKingRow =
            !_isKing(val) && ((player == 1 && jr == 0) || (player == 2 && jr == _n - 1));
        nextBoard[dst] = reachedKingRow ? (player == 1 ? 2 : -2) : val;

        final nextPath = [...path, dst];
        final nextCap = [...captured, mid];
        if (reachedKingRow) {
          out.add(CheckersMove(nextPath, nextCap));
        } else {
          _collectJumpChains(nextBoard, dst, player, nextPath, nextCap, out);
        }
      }
    }

    if (!extended && captured.isNotEmpty) {
      out.add(CheckersMove(path, captured));
    }
  }

  /// Executes a single UI step/jump from [from] to [to]. Returns true if legal.
  bool makeInteractiveMove(int from, int to) {
    if (finished) return false;
    if (_owner(_board[from]) != _turn) return false;
    if (_forcedChainCell != null && from != _forcedChainCell) return false;

    final mustCapture = _forcedChainCell != null || _playerHasCapture(_board, _turn);
    final options = _immediateMovesForCell(_board, from, capturesOnly: mustCapture);
    final match = options.where((m) => m.$1 == to).toList();
    if (match.isEmpty) return false;

    _undo.add(
      _CheckersUndo(
        List<int>.from(_board),
        _turn,
        _quietMoves,
        _forcedChainCell,
      ),
    );

    final (dst, capCell) = match.first;
    final piece = _board[from];
    _board[from] = 0;
    if (capCell != null) {
      _board[capCell] = 0;
      _quietMoves = 0;
    } else {
      _quietMoves += 1;
    }

    final dstRow = dst ~/ _n;
    final promoted = !_isKing(piece) &&
        ((_turn == 1 && dstRow == 0) || (_turn == 2 && dstRow == _n - 1));
    _board[dst] = promoted ? (_turn == 1 ? 2 : -2) : piece;
    _lastFrom = from;
    _lastTo = dst;

    if (capCell != null && !promoted) {
      final followUps =
          _immediateMovesForCell(_board, dst, capturesOnly: true);
      if (followUps.isNotEmpty) {
        _forcedChainCell = dst;
        _selected = dst;
        return true;
      }
    }

    _forcedChainCell = null;
    _selected = null;
    _endTurn();
    return true;
  }

  void _applyFullMove(List<int> board, CheckersMove move, int player) {
    final piece = board[move.from];
    board[move.from] = 0;
    for (final cap in move.captured) {
      board[cap] = 0;
    }
    final dstRow = move.to ~/ _n;
    final promoted = !_isKing(piece) &&
        ((player == 1 && dstRow == 0) || (player == 2 && dstRow == _n - 1));
    board[move.to] = promoted ? (player == 1 ? 2 : -2) : piece;
  }

  void _endTurn() {
    final nextPlayer = 3 - _turn;
    final nextMoves = legalMovesForPlayer(_board, nextPlayer);
    if (nextMoves.isEmpty) {
      _humanWon = _turn == 1;
      result = '${_playerName(_turn)} wins!';
      if (_vsComputer && _turn == 1) {
        record(1);
      }
      return;
    }
    if (_quietMoves >= 60) {
      _humanWon = false;
      result = 'Draw · 60 quiet moves';
      return;
    }
    _turn = nextPlayer;
    if (_isBotTurn) {
      _botDelay = 0.32;
    }
  }

  @override
  void tick(double dt) {
    if (!_isBotTurn) return;
    _botDelay -= dt;
    if (_botDelay > 0) return;

    final move = _pickBotMove();
    _undo.add(
      _CheckersUndo(
        List<int>.from(_board),
        _turn,
        _quietMoves,
        null,
      ),
    );
    _lastFrom = move.from;
    _lastTo = move.to;
    if (move.isCapture) {
      _quietMoves = 0;
    } else {
      _quietMoves += 1;
    }
    _applyFullMove(_board, move, 2);
    _endTurn();
  }

  CheckersMove _pickBotMove() {
    final moves = legalMovesForPlayer(_board, 2);
    if (moves.length == 1) return moves.first;

    if (!_isHard) {
      // Easy computer prefers captures or reasonable semi-random moves.
      moves.sort((a, b) => b.captured.length.compareTo(a.captured.length));
      if (random.nextDouble() < 0.65) {
        return moves[random.nextInt(min(2, moves.length))];
      }
      return moves[random.nextInt(moves.length)];
    }

    int bestScore = -999999;
    final bestMoves = <CheckersMove>[];
    for (final move in moves) {
      final copy = List<int>.from(_board);
      _applyFullMove(copy, move, 2);
      final score = -_negamax(copy, 1, 4, -999999, 999999);
      if (score > bestScore) {
        bestScore = score;
        bestMoves
          ..clear()
          ..add(move);
      } else if (score == bestScore) {
        bestMoves.add(move);
      }
    }
    return bestMoves[random.nextInt(bestMoves.length)];
  }

  int _negamax(List<int> board, int player, int depth, int alpha, int beta) {
    final moves = legalMovesForPlayer(board, player);
    if (moves.isEmpty) {
      return -10000 - depth;
    }
    if (depth == 0) {
      return _evaluate(board, player);
    }

    int best = -999999;
    for (final move in moves) {
      final next = List<int>.from(board);
      _applyFullMove(next, move, player);
      final val = -_negamax(next, 3 - player, depth - 1, -beta, -alpha);
      if (val > best) best = val;
      if (best > alpha) alpha = best;
      if (alpha >= beta) break;
    }
    return best;
  }

  int _evaluate(List<int> board, int povPlayer) {
    int score = 0;
    for (int i = 0; i < _n * _n; i++) {
      final v = board[i];
      if (v == 0) continue;
      final r = i ~/ _n;
      final c = i % _n;
      final center = (c >= 2 && c <= 5 && r >= 2 && r <= 5) ? 6 : 0;
      if (v == 1) {
        final adv = (7 - r) * 3;
        final back = r == 7 ? 8 : 0;
        score += 100 + adv + center + back;
      } else if (v == 2) {
        score += 175 + center * 2;
      } else if (v == -1) {
        final adv = r * 3;
        final back = r == 0 ? 8 : 0;
        score -= 100 + adv + center + back;
      } else if (v == -2) {
        score -= 175 + center * 2;
      }
    }
    return povPlayer == 1 ? score : -score;
  }

  @override
  void down(Offset p) {
    if (finished || _isBotTurn) return;
    final idx = cell(p);

    if (_selected != null && makeInteractiveMove(_selected!, idx)) {
      return;
    }

    if (_forcedChainCell != null) {
      _selected = _forcedChainCell;
      return;
    }

    if (_owner(_board[idx]) == _turn) {
      final mustCapture = _playerHasCapture(_board, _turn);
      final opts = _immediateMovesForCell(_board, idx, capturesOnly: mustCapture);
      if (opts.isNotEmpty) {
        _selected = idx;
        return;
      }
    }
    _selected = null;
  }

  @override
  void draw(Canvas c, Size s) {
    final c1 = playerColour(options, 1);
    final c2 = playerColour(options, 2);
    final cellSpan = s.width / _n;

    // 8x8 checkerboard
    for (int i = 0; i < _n * _n; i++) {
      final r = i ~/ _n;
      final col = i % _n;
      final rect = tile(i, s);
      final dark = (r + col).isOdd;
      c.drawRect(
        rect,
        Paint()
          ..color = dark ? const Color(0xFF4A3525) : const Color(0xFFE6D5B8),
      );
      if (i == _lastFrom || i == _lastTo) {
        c.drawRect(
          rect,
          Paint()..color = const Color(0xFFFFD166).withValues(alpha: 0.25),
        );
      }
    }

    // Legal destination hints for selected piece (or forced capture piece highlight)
    final mustCapture = _forcedChainCell != null ||
        (!_isBotTurn && _playerHasCapture(_board, _turn));
    if (_selected != null && !finished && !_isBotTurn) {
      final selRect = tile(_selected!, s);
      c.drawRect(
        selRect,
        Paint()
          ..color = const Color(0xFFFFD166).withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = cellSpan * 0.08,
      );
      final opts = _immediateMovesForCell(
        _board,
        _selected!,
        capturesOnly: mustCapture,
      );
      for (final (to, cap) in opts) {
        final centerPt = center(to);
        final pt = Offset(centerPt.dx * s.width, centerPt.dy * s.height);
        c.drawCircle(
          pt,
          cellSpan * (cap != null ? 0.2 : 0.14),
          Paint()
            ..color = (cap != null
                    ? const Color(0xFF06D6A0)
                    : const Color(0xFFFFD166))
                .withValues(alpha: 0.85),
        );
      }
    }

    // Draw checkers pieces
    for (int i = 0; i < _n * _n; i++) {
      final v = _board[i];
      if (v == 0) continue;
      final centerPt = center(i);
      final pt = Offset(centerPt.dx * s.width, centerPt.dy * s.height);
      final color = v > 0 ? c1 : c2;
      final rad = cellSpan * 0.37;

      // Subtle shadow & rim
      c.drawCircle(
        pt + Offset(0, rad * 0.1),
        rad,
        Paint()..color = Colors.black.withValues(alpha: 0.35),
      );
      c.drawCircle(pt, rad, Paint()..color = color);
      c.drawCircle(
        pt,
        rad * 0.72,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = rad * 0.1,
      );
      c.drawCircle(
        pt,
        rad,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = rad * 0.08,
      );

      if (_isKing(v)) {
        final tp = TextPainter(
          text: TextSpan(
            text: '♛',
            style: TextStyle(
              color: Colors.white,
              fontSize: rad * 1.05,
              fontWeight: FontWeight.w800,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 3)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(c, Offset(pt.dx - tp.width / 2, pt.dy - tp.height / 2));
      }
    }
  }
}

