import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import '../../models/game_model.dart';
import 'chess_engine.dart';
import 'chess_models.dart';

part 'chess_evaluation.dart';
part 'chess_openings.dart';
part 'chess_search.dart';
part 'search_position.dart';

class ChessBot {
  ChessBot({Random? random}) : _random = random ?? Random();
  final Random _random;
  _Table? _table;
  int lastDepth = 0, lastNodes = 0;
  static const _mateScore = 1000000;

  static Future<ChessMove?> chooseMoveAsync(
    ChessEngine engine,
    GameDifficulty difficulty, {
    int? seed,
  }) {
    final snapshot = engine.clone();
    return Isolate.run(
      () => ChessBot(random: Random(seed)).chooseMove(snapshot, difficulty),
    );
  }

  ChessMove? chooseMove(
    ChessEngine engine,
    GameDifficulty difficulty, {
    Duration? budget,
    bool useBook = true,
  }) {
    lastDepth = lastNodes = 0;
    if (engine.status.isGameOver) return null;
    final legalMoves = engine.allLegalMoves();
    if (legalMoves.isEmpty) return null;
    if (legalMoves.length == 1) return legalMoves.first;
    if (difficulty == GameDifficulty.easy) {
      return _chooseEasyMove(engine, legalMoves);
    }
    if (difficulty == GameDifficulty.medium) return _medium(engine, legalMoves);

    final extreme = difficulty == GameDifficulty.extreme;
    if (useBook && engine.fullMoveNumber <= (extreme ? 6 : 2)) {
      final key = engine.positionKey;
      final choices = _book[key];
      if (choices != null && (engine.positionCounts[key] ?? 0) < 2) {
        final options = legalMoves
            .where((m) => choices.contains(_encode(m)))
            .toList();
        if (options.isNotEmpty) return options[_random.nextInt(options.length)];
      }
    }
    final position = _Position(engine);
    final requested = budget ?? Duration(milliseconds: extreme ? 2300 : 800);
    final search = _Search(
      position,
      extreme ? (_table ??= _Table()) : null,
      requested > const Duration(seconds: 5)
          ? const Duration(seconds: 5)
          : requested,
      extreme ? 24 : (position.pieces <= 10 ? 4 : 3),
    );
    final best = search.find(legalMoves);
    lastDepth = search.depthReached;
    lastNodes = search.nodes;
    return legalMoves.firstWhere((m) => _encode(m) == best);
  }

  // Evaluate every reply exactly. Randomness must not raise a pruning
  // bound and make an unexamined move appear stronger than it is.
  ChessMove _medium(ChessEngine game, List<ChessMove> moves) {
    var best = -2 * _mateScore;
    var choice = moves.first;
    for (final move in moves) {
      final after = game.clone()..applyMoveFast(move);
      final replies = after.allLegalMoves();
      if (replies.isEmpty && after.isInCheck(after.turn)) return move;
      var score = 0;
      if (replies.isNotEmpty && after.halfMoveClock < 100) {
        score = _mateScore;
        for (final reply in replies) {
          final finalBoard = after.clone()..applyMoveFast(reply);
          final loss =
              finalBoard.isInCheck(game.turn) &&
              finalBoard.allLegalMoves().isEmpty;
          score = min(
            score,
            loss ? -_mateScore : _evaluateFor(finalBoard, game.turn),
          );
        }
        if (score.abs() < _mateScore) score += _random.nextInt(17) - 8;
      }
      if (score > best) {
        best = score;
        choice = move;
      }
    }
    return choice;
  }

  /// Legal leaf count for checking the fast board against known perft positions.
  static int countSearchPositions(ChessEngine game, int depth) {
    RangeError.checkValueInInterval(depth, 0, _maxPly - 1);
    final p = _Position(game);
    int visit(int remaining) {
      if (remaining == 0) return 1;
      final start = p.hash;
      var total = 0;
      final moves = <int>[];
      p.generate(moves);
      for (final m in moves) {
        p.make(m);
        if (!p.checked(-p.side)) total += visit(remaining - 1);
        p.unmake(m);
        assert(start == p.hash);
      }
      return total;
    }

    return visit(depth);
  }

  ChessMove _chooseEasyMove(ChessEngine engine, List<ChessMove> moves) {
    final maximizingColor = engine.turn;
    final scored = <(ChessMove, int)>[];

    for (final move in moves) {
      final sim = engine.clone()..applyMoveFast(move);
      var score = _evaluateFor(sim, maximizingColor);
      if (sim.allLegalMoves().isEmpty) {
        score = sim.isInCheck(sim.turn) ? _mateScore : 0;
      }
      // Significant randomness so easy mode makes occasional casual errors.
      score += _random.nextInt(121) - 60;
      scored.add((move, score));
    }

    scored.sort((a, b) => b.$2.compareTo(a.$2));
    // Pick randomly among top 3 candidates when available.
    final poolSize = min(3, scored.length);
    return scored[_random.nextInt(poolSize)].$1;
  }

  int _evaluateFor(ChessEngine engine, PieceColor perspective) {
    int whiteScore = 0;
    int blackScore = 0;

    for (var r = 0; r < 8; r++) {
      for (var c = 0; c < 8; c++) {
        final p = engine.board[r][c];
        if (p == null) continue;
        final pstRow = p.color == PieceColor.white ? r : 7 - r;
        final positional = _pstScore(p.type, pstRow, c);
        final total = p.type.value + positional;
        if (p.color == PieceColor.white) {
          whiteScore += total;
        } else {
          blackScore += total;
        }
      }
    }

    final diff = whiteScore - blackScore;
    return perspective == PieceColor.white ? diff : -diff;
  }

  static int _pstScore(PieceType type, int row, int col) {
    switch (type) {
      case PieceType.pawn:
        return _pawnPst[row][col];
      case PieceType.knight:
        return _knightPst[row][col];
      case PieceType.bishop:
        return _bishopPst[row][col];
      case PieceType.rook:
        return _rookPst[row][col];
      case PieceType.queen:
        return _queenPst[row][col];
      case PieceType.king:
        return _kingPst[row][col];
    }
  }

  static const _pawnPst = [
    [0, 0, 0, 0, 0, 0, 0, 0],
    [50, 50, 50, 50, 50, 50, 50, 50],
    [10, 10, 20, 30, 30, 20, 10, 10],
    [5, 5, 10, 25, 25, 10, 5, 5],
    [0, 0, 0, 20, 20, 0, 0, 0],
    [5, -5, -10, 0, 0, -10, -5, 5],
    [5, 10, 10, -20, -20, 10, 10, 5],
    [0, 0, 0, 0, 0, 0, 0, 0],
  ];

  static const _knightPst = [
    [-50, -40, -30, -30, -30, -30, -40, -50],
    [-40, -20, 0, 0, 0, 0, -20, -40],
    [-30, 0, 10, 15, 15, 10, 0, -30],
    [-30, 5, 15, 20, 20, 15, 5, -30],
    [-30, 0, 15, 20, 20, 15, 0, -30],
    [-30, 5, 10, 15, 15, 10, 5, -30],
    [-40, -20, 0, 5, 5, 0, -20, -40],
    [-50, -40, -30, -30, -30, -30, -40, -50],
  ];

  static const _bishopPst = [
    [-20, -10, -10, -10, -10, -10, -10, -20],
    [-10, 0, 0, 0, 0, 0, 0, -10],
    [-10, 0, 5, 10, 10, 5, 0, -10],
    [-10, 5, 5, 10, 10, 5, 5, -10],
    [-10, 0, 10, 10, 10, 10, 0, -10],
    [-10, 10, 10, 10, 10, 10, 10, -10],
    [-10, 5, 0, 0, 0, 0, 5, -10],
    [-20, -10, -10, -10, -10, -10, -10, -20],
  ];

  static const _rookPst = [
    [0, 0, 0, 0, 0, 0, 0, 0],
    [5, 10, 10, 10, 10, 10, 10, 5],
    [-5, 0, 0, 0, 0, 0, 0, -5],
    [-5, 0, 0, 0, 0, 0, 0, -5],
    [-5, 0, 0, 0, 0, 0, 0, -5],
    [-5, 0, 0, 0, 0, 0, 0, -5],
    [-5, 0, 0, 0, 0, 0, 0, -5],
    [0, 0, 0, 5, 5, 0, 0, 0],
  ];

  static const _queenPst = [
    [-20, -10, -10, -5, -5, -10, -10, -20],
    [-10, 0, 0, 0, 0, 0, 0, -10],
    [-10, 0, 5, 5, 5, 5, 0, -10],
    [-5, 0, 5, 5, 5, 5, 0, -5],
    [0, 0, 5, 5, 5, 5, 0, -5],
    [-10, 5, 5, 5, 5, 5, 0, -10],
    [-10, 0, 5, 0, 0, 0, 0, -10],
    [-20, -10, -10, -5, -5, -10, -10, -20],
  ];

  static const _kingPst = [
    [-30, -40, -40, -50, -50, -40, -40, -30],
    [-30, -40, -40, -50, -50, -40, -40, -30],
    [-30, -40, -40, -50, -50, -40, -40, -30],
    [-30, -40, -40, -50, -50, -40, -40, -30],
    [-20, -30, -30, -40, -40, -30, -30, -20],
    [-10, -20, -20, -20, -20, -20, -20, -10],
    [20, 20, 0, 0, 0, 0, 20, 20],
    [20, 30, 10, 0, 0, 10, 30, 20],
  ];
}
