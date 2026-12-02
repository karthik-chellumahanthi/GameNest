import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/utils/dialog_helper.dart';
import '../../models/game_model.dart';
import 'chess_board.dart';
import 'chess_bot.dart';
import 'chess_engine.dart';
import 'chess_models.dart';
import 'chess_piece_painter.dart';

class ChessGameScreen extends StatefulWidget {
  final GameModeModel gameMode;
  final Future<ChessMove?> Function(
    ChessEngine engine,
    GameDifficulty difficulty,
  )? botMovePicker;

  const ChessGameScreen({
    super.key,
    required this.gameMode,
    this.botMovePicker,
  });

  @override
  State<ChessGameScreen> createState() => _ChessGameScreenState();
}

class _ChessGameScreenState extends State<ChessGameScreen> {
  final ChessEngine _engine = ChessEngine();

  BoardPos? _selectedSquare;
  List<ChessMove> _legalMovesFromSelected = [];
  bool _flipped = false;
  bool _botThinking = false;
  int _gameGeneration = 0;
  bool _dialogOpen = false;
  bool _gameOverDialogShown = false;

  bool get _isBotMode => widget.gameMode.mode == GameMode.botMode;
  GameDifficulty get _difficulty =>
      widget.gameMode.difficulty ?? GameDifficulty.medium;
  PieceColor get _humanColor =>
      widget.gameMode.playAsWhite ? PieceColor.white : PieceColor.black;
  PieceColor get _botColor => _humanColor.opponent;

  bool get _isBotsTurn =>
      _isBotMode && !_engine.status.isGameOver && _engine.turn == _botColor;

  bool get _canUndoMove {
    if (_botThinking || !_engine.canUndo) return false;
    if (_isBotMode && _engine.turn == _humanColor) {
      return _engine.moveCount >= 2;
    }
    return true;
  }

  String get _difficultyLabel => switch (_difficulty) {
        GameDifficulty.easy => 'Easy',
        GameDifficulty.medium => 'Medium',
        GameDifficulty.hard => 'Hard',
      };

  @override
  void initState() {
    super.initState();
    _flipped = _isBotMode && _humanColor == PieceColor.black;
    if (_isBotsTurn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _playBotTurn());
    }
  }

  void _onSquareTap(BoardPos pos) {
    if (_botThinking || _isBotsTurn || _engine.status.isGameOver) return;

    // Check if tapped square is a legal destination for the selected piece.
    final matchingMoves =
        _legalMovesFromSelected.where((m) => m.to == pos).toList();
    if (matchingMoves.isNotEmpty) {
      if (matchingMoves.length > 1) {
        _choosePromotionAndMove(matchingMoves);
      } else {
        _executeMove(matchingMoves.first);
      }
      return;
    }

    // Deselect if tapping the already selected square.
    if (_selectedSquare == pos) {
      setState(() {
        _selectedSquare = null;
        _legalMovesFromSelected = [];
      });
      return;
    }

    // Select a piece belonging to the side to move.
    final piece = _engine.pieceAt(pos);
    if (piece != null && piece.color == _engine.turn) {
      setState(() {
        _selectedSquare = pos;
        _legalMovesFromSelected = _engine.legalMovesFor(pos);
      });
    } else {
      setState(() {
        _selectedSquare = null;
        _legalMovesFromSelected = [];
      });
    }
  }

  Future<void> _choosePromotionAndMove(List<ChessMove> promoMoves) async {
    final color = _engine.turn;
    final chosen = await showDialog<ChessMove>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Promote Pawn'),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: promoMoves.map((move) {
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => Navigator.of(dialogContext).pop(move),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0D9B5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF4A3321), width: 1.5),
                ),
                child: ChessPieceWidget(
                  piece: ChessPiece(
                    color: color,
                    type: move.promotion ?? PieceType.queen,
                  ),
                  size: 44,
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
    if (chosen != null && mounted) {
      _executeMove(chosen);
    }
  }

  void _executeMove(ChessMove move) {
    final moved = _engine.makeMove(move);
    if (!moved) return;

    setState(() {
      _selectedSquare = null;
      _legalMovesFromSelected = [];
    });

    if (_engine.status.isGameOver) {
      _maybeShowGameOverDialog();
      return;
    }

    if (_isBotsTurn) {
      _playBotTurn();
    }
  }

  Future<void> _playBotTurn() async {
    if (_botThinking || !_isBotsTurn) return;

    final gen = _gameGeneration;
    setState(() => _botThinking = true);

    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted || gen != _gameGeneration) return;

    final picker = widget.botMovePicker ?? ChessBot.chooseMoveAsync;
    final botMove = await picker(_engine, _difficulty);
    if (!mounted || gen != _gameGeneration) return;

    _botThinking = false;
    if (botMove != null) {
      _engine.makeMove(botMove);
    }

    setState(() {
      _selectedSquare = null;
      _legalMovesFromSelected = [];
    });

    if (_engine.status.isGameOver) {
      _maybeShowGameOverDialog();
    }
  }

  void _undoMove() {
    if (!_canUndoMove) return;

    if (_isBotMode) {
      // Undo bot's response plus the player's move when it's player's turn.
      if (_engine.turn == _humanColor && _engine.moveCount >= 2) {
        _engine.undoMove();
        _engine.undoMove();
      } else {
        _engine.undoMove();
      }
    } else {
      _engine.undoMove();
    }

    setState(() {
      _selectedSquare = null;
      _legalMovesFromSelected = [];
      _gameOverDialogShown = false;
    });
  }

  void _restartGame() {
    _gameGeneration++;
    _botThinking = false;
    _gameOverDialogShown = false;
    _engine.reset();
    setState(() {
      _selectedSquare = null;
      _legalMovesFromSelected = [];
    });
    if (_isBotsTurn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _playBotTurn());
    }
  }

  Future<void> _confirmRestart() async {
    if (_dialogOpen || !mounted) return;
    if (_engine.moveCount == 0 || _engine.status.isGameOver) {
      _restartGame();
      return;
    }
    _dialogOpen = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restart Game?'),
        content: const Text(
          'Are you sure you want to restart? Current board progress will be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Restart', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    _dialogOpen = false;
    if (confirmed == true && mounted) {
      _restartGame();
    }
  }

  Future<void> _confirmExit() async {
    if (_dialogOpen || !mounted) return;
    _dialogOpen = true;
    final shouldExit = await DialogHelper.showExitConfirmation(context);
    _dialogOpen = false;
    if (shouldExit && mounted) {
      Navigator.of(context).pop();
    }
  }

  void _maybeShowGameOverDialog() {
    if (_gameOverDialogShown || !_engine.status.isGameOver || !mounted) return;
    _gameOverDialogShown = true;

    final (title, message) = _resultText();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Review Board'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _restartGame();
              },
              child: const Text('Play Again'),
            ),
          ],
        ),
      );
    });
  }

  (String, String) _resultText() {
    switch (_engine.status) {
      case ChessGameStatus.checkmate:
        final winner = _engine.winner!;
        if (_isBotMode) {
          return winner == _botColor
              ? ('Checkmate', 'Bot ($_difficultyLabel) wins the match!')
              : ('Checkmate!', 'You defeated the $_difficultyLabel Bot!');
        }
        return ('Checkmate!', '${winner.label} wins the game!');
      case ChessGameStatus.stalemate:
        return ('Draw', 'Game ended in a stalemate.');
      case ChessGameStatus.drawInsufficientMaterial:
        return ('Draw', 'Draw by insufficient material.');
      case ChessGameStatus.drawFiftyMove:
        return ('Draw', 'Draw by the 50-move rule.');
      case ChessGameStatus.drawThreefold:
        return ('Draw', 'Draw by threefold repetition.');
      case ChessGameStatus.playing:
      case ChessGameStatus.check:
        return ('', '');
    }
  }

  String _statusBannerText() {
    if (_botThinking) return 'Bot ($_difficultyLabel) is thinking…';
    switch (_engine.status) {
      case ChessGameStatus.checkmate:
        return 'Checkmate — ${_engine.winner!.label} wins';
      case ChessGameStatus.stalemate:
        return 'Stalemate — Draw';
      case ChessGameStatus.drawInsufficientMaterial:
        return 'Draw — Insufficient material';
      case ChessGameStatus.drawFiftyMove:
        return 'Draw — 50-move rule';
      case ChessGameStatus.drawThreefold:
        return 'Draw — Threefold repetition';
      case ChessGameStatus.check:
        return '${_engine.turn.label} is in Check!';
      case ChessGameStatus.playing:
        if (_isBotMode) {
          return _engine.turn == _botColor
              ? 'Bot ($_difficultyLabel) turn'
              : 'Your turn (${_humanColor.label})';
        }
        return "${_engine.turn.label}'s turn";
    }
  }

  String _playerName(PieceColor color) {
    if (_isBotMode) {
      return color == _botColor
          ? 'Bot ($_difficultyLabel)'
          : 'You (${color.label})';
    }
    return color == PieceColor.white ? 'Player 1 (White)' : 'Player 2 (Black)';
  }

  @override
  Widget build(BuildContext context) {
    final topColor = _flipped ? PieceColor.white : PieceColor.black;
    final bottomColor = _flipped ? PieceColor.black : PieceColor.white;
    final checkedKingPos = _engine.status == ChessGameStatus.check ||
            _engine.status == ChessGameStatus.checkmate
        ? _engine.findKing(_engine.turn)
        : null;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _confirmExit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _isBotMode ? 'Chess • $_difficultyLabel' : 'Chess • 2P',
            overflow: TextOverflow.ellipsis,
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _confirmExit,
          ),
          actions: [
            IconButton(
              tooltip: 'Flip board',
              icon: const Icon(Icons.swap_vert),
              onPressed: () => setState(() => _flipped = !_flipped),
            ),
            IconButton(
              tooltip: 'Undo move',
              icon: const Icon(Icons.undo),
              onPressed: _canUndoMove ? _undoMove : null,
            ),
            IconButton(
              tooltip: 'Restart',
              icon: const Icon(Icons.refresh),
              onPressed: _confirmRestart,
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Reserve vertical room for status banner + 2 player strips + gaps.
              final maxBoardW = constraints.maxWidth - 16;
              final maxBoardH = constraints.maxHeight - 180;
              final boardSize = max(220.0, min(maxBoardW, maxBoardH));
              final freeSpace =
                  max(0.0, constraints.maxHeight - boardSize - 110);
              final boardGap = (freeSpace * 0.10).clamp(12.0, 24.0);

              return Column(
                children: [
                  const Spacer(flex: 3),
                  _buildStatusChip(),
                  const SizedBox(height: 8),
                  _buildPlayerBar(topColor, boardSize),
                  SizedBox(height: boardGap),
                  Center(
                    child: ChessBoard(
                      board: _engine.board,
                      boardSize: boardSize,
                      selectedSquare: _selectedSquare,
                      legalMovesFromSelected: _legalMovesFromSelected,
                      lastMove: _engine.lastMove,
                      checkedKingPos: checkedKingPos,
                      flipped: _flipped,
                      onSquareTap: _onSquareTap,
                    ),
                  ),
                  SizedBox(height: boardGap),
                  _buildPlayerBar(bottomColor, boardSize),
                  const Spacer(flex: 2),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildStatusChip() {
    final isAlert = _engine.status == ChessGameStatus.check ||
        _engine.status == ChessGameStatus.checkmate;
    final isOver = _engine.status.isGameOver;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: isAlert
            ? Colors.red.shade50
            : isOver
                ? Colors.amber.shade50
                : Colors.deepPurple.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isAlert
              ? Colors.red.shade400
              : isOver
                  ? Colors.amber.shade700
                  : Colors.deepPurple.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_botThinking) ...[
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
          ],
          Text(
            _statusBannerText(),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isAlert ? Colors.red.shade800 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerBar(PieceColor color, double width) {
    final isActive = !_engine.status.isGameOver && _engine.turn == color;
    // Pieces captured *by* this player are opponent-colored pieces.
    final capturedByThisPlayer = color == PieceColor.white
        ? _engine.capturedBlack
        : _engine.capturedWhite;
    final advWhite = _engine.materialAdvantageWhite;
    final advantage = color == PieceColor.white ? advWhite : -advWhite;

    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isActive
            ? Colors.deepPurple.withValues(alpha: 0.1)
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isActive ? Colors.deepPurple : Colors.grey.shade300,
          width: isActive ? 1.8 : 1,
        ),
      ),
      child: Row(
        children: [
          ChessPieceWidget(
            piece: ChessPiece(color: color, type: PieceType.king),
            size: 24,
          ),
          const SizedBox(width: 8),
          Text(
            _playerName(color),
            style: TextStyle(
              fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
              fontSize: 13.5,
            ),
          ),
          if (advantage > 0) ...[
            const SizedBox(width: 6),
            Text(
              '+$advantage',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.green.shade700,
              ),
            ),
          ],
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                children: capturedByThisPlayer
                    .map(
                      (p) => Padding(
                        padding: const EdgeInsets.only(left: 2),
                        child: ChessPieceWidget(piece: p, size: 17),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
