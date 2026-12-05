import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../models/game_model.dart';
import 'chess_engine.dart';
import 'chess_models.dart';

class _BotSearchRequest {
  final ChessEngine engine;
  final GameDifficulty difficulty;
  final int seed;

  const _BotSearchRequest(this.engine, this.difficulty, this.seed);
}

ChessMove? _runBotSearch(_BotSearchRequest req) {
  return ChessBot(
    random: Random(req.seed),
  ).chooseMove(req.engine, req.difficulty);
}

class ChessBot {
  ChessBot({Random? random}) : _random = random ?? Random();

  final Random _random;

  static const int _mateScore = 1000000;

  /// Runs bot search in a background isolate so the UI remains responsive.
  static Future<ChessMove?> chooseMoveAsync(
    ChessEngine engine,
    GameDifficulty difficulty, {
    int? seed,
  }) {
    return compute(
      _runBotSearch,
      _BotSearchRequest(
        engine.clone(),
        difficulty,
        seed ?? Random().nextInt(1 << 30),
      ),
    );
  }

  /// Synchronous move selection for [difficulty].
  ChessMove? chooseMove(ChessEngine engine, GameDifficulty difficulty) {
    final legalMoves = engine.allLegalMoves();
    if (legalMoves.isEmpty) return null;

    switch (difficulty) {
      case GameDifficulty.easy:
        return _chooseEasyMove(engine, legalMoves);
      case GameDifficulty.medium:
        return _searchBestMove(engine, legalMoves, depth: 2, jitter: 8);
      case GameDifficulty.hard:
        return _searchBestMove(
          engine,
          legalMoves,
          depth: 3,
          jitter: 0,
          quiesce: true,
        );
    }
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

  ChessMove _searchBestMove(
    ChessEngine engine,
    List<ChessMove> legalMoves, {
    required int depth,
    required int jitter,
    bool quiesce = false,
  }) {
    final aiColor = engine.turn;
    final ordered = _orderMoves(engine, legalMoves);

    ChessMove bestMove = ordered.first;
    int bestScore = -_mateScore * 2;
    int alpha = -_mateScore * 2;
    final int beta = _mateScore * 2;

    for (final move in ordered) {
      final sim = engine.clone()..applyMoveFast(move);
      var score = -_alphaBeta(
        sim,
        depth - 1,
        -beta,
        -alpha,
        sim.turn,
        aiColor,
        quiesce: quiesce,
      );
      if (jitter > 0 && score.abs() < _mateScore ~/ 2) {
        score += _random.nextInt(jitter * 2 + 1) - jitter;
      }
      if (score > bestScore) {
        bestScore = score;
        bestMove = move;
      }
      if (score > alpha) {
        alpha = score;
      }
    }

    return bestMove;
  }

  int _alphaBeta(
    ChessEngine engine,
    int depth,
    int alpha,
    int beta,
    PieceColor sideToMove,
    PieceColor rootColor, {
    required bool quiesce,
  }) {
    final legalMoves = engine.allLegalMoves(sideToMove);
    if (legalMoves.isEmpty) {
      if (engine.isInCheck(sideToMove)) {
        // Prefer faster checkmates (larger depth remaining = earlier mate).
        return -(_mateScore + depth * 100);
      }
      return 0; // Stalemate
    }

    if (engine.halfMoveClock >= 100) return 0;

    if (depth <= 0) {
      if (quiesce) {
        return _quiescence(engine, alpha, beta, 2, legalMoves);
      }
      return _evaluateFor(engine, sideToMove);
    }

    final ordered = _orderMoves(engine, legalMoves);
    var best = -_mateScore * 2;

    for (final move in ordered) {
      final sim = engine.clone()..applyMoveFast(move);
      final score = -_alphaBeta(
        sim,
        depth - 1,
        -beta,
        -alpha,
        sim.turn,
        rootColor,
        quiesce: quiesce,
      );
      if (score > best) best = score;
      if (score > alpha) alpha = score;
      if (alpha >= beta) break;
    }

    return best;
  }

  /// Extends tactical positions with captures, promotions and check evasions.
  int _quiescence(
    ChessEngine engine,
    int alpha,
    int beta,
    int maxQDepth,
    List<ChessMove> legalMoves,
  ) {
    final inCheck = engine.isInCheck(engine.turn);
    if (legalMoves.isEmpty) return inCheck ? -_mateScore : 0;
    if (engine.halfMoveClock >= 100) return 0;

    final evaluation = _evaluateFor(engine, engine.turn);
    if (maxQDepth <= 0) return evaluation;
    if (!inCheck) {
      // A player in check has to make a legal reply.
      if (evaluation >= beta) return beta;
      if (alpha < evaluation) alpha = evaluation;
    }

    final replies = inCheck
        ? legalMoves
        : legalMoves
              .where(
                (move) => move.capturedPiece != null || move.promotion != null,
              )
              .toList();
    final ordered = _orderMoves(engine, replies);
    for (final move in ordered) {
      final sim = engine.clone()..applyMoveFast(move);
      final score = -_quiescence(
        sim,
        -beta,
        -alpha,
        maxQDepth - 1,
        sim.allLegalMoves(),
      );
      if (score >= beta) return beta;
      if (score > alpha) alpha = score;
    }
    return alpha;
  }

  List<ChessMove> _orderMoves(ChessEngine engine, List<ChessMove> moves) {
    final copy = List<ChessMove>.from(moves);
    copy.sort(
      (a, b) => _movePriority(engine, b).compareTo(_movePriority(engine, a)),
    );
    return copy;
  }

  int _movePriority(ChessEngine engine, ChessMove move) {
    var score = 0;
    final attacker = engine.pieceAt(move.from);
    if (move.capturedPiece != null) {
      // MVV-LVA: prefer capturing valuable pieces with cheap attackers.
      score +=
          10 * move.capturedPiece!.type.value - (attacker?.type.value ?? 0);
    }
    if (move.promotion != null) {
      score += move.promotion!.value;
    }
    if (move.isCastleKingSide || move.isCastleQueenSide) {
      score += 60;
    }
    return score;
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
