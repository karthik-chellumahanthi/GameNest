import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/utils/dialog_helper.dart';
import '../../core/utils/game_delay.dart';
import '../../core/widgets/game_lifecycle.dart';
import '../../core/widgets/game_home_button.dart';

import '../../models/game_model.dart';
import 'chess_board.dart';
import 'chess_worker.dart';
import 'chess_engine.dart';
import 'chess_models.dart';
import 'chess_piece_painter.dart';
import 'chess_save.dart';

class ChessGameScreen extends StatefulWidget {
  final GameModeModel gameMode;
  final Future<ChessMove?> Function(
    ChessEngine engine,
    GameDifficulty difficulty,
  )?
  botMovePicker;

  const ChessGameScreen({
    super.key,
    required this.gameMode,
    this.botMovePicker,
  });

  @override
  State<ChessGameScreen> createState() => _ChessGameScreenState();
}

class _ChessGameScreenState extends State<ChessGameScreen> {
  ChessEngine _engine = ChessEngine();
  SharedPreferences? _prefs;

  BoardPos? _selectedSquare;
  List<ChessMove> _legalMovesFromSelected = [];
  ChessMove? _hintMove;
  bool _hintLoading = false;
  bool _hintPromptOpen = false;
  int _hintGeneration = 0;
  bool _flipped = false;
  bool _botThinking = false;
  final _worker = ChessWorker();
  final _delay = GameDelay();
  int _gameGeneration = 0;
  bool _dialogOpen = false;
  bool _gameOverDialogShown = false;
  bool _reviewingResult = false;
  bool _usedAdContinue = false;

  bool get _isBotMode => widget.gameMode.mode == GameMode.botMode;
  GameDifficulty get _difficulty =>
      widget.gameMode.difficulty ?? GameDifficulty.medium;
  PieceColor get _humanColor =>
      widget.gameMode.playAsWhite ? PieceColor.white : PieceColor.black;
  PieceColor get _botColor => _humanColor.opponent;

  bool get _isBotsTurn =>
      _isBotMode && !_engine.status.isGameOver && _engine.turn == _botColor;

  bool get _canUndoMove {
    if (_hintPromptOpen || _botThinking || !_engine.canUndo) return false;
    if (_isBotMode && _engine.status.isGameOver) return false;
    if (_isBotMode && _engine.turn == _humanColor) {
      return _engine.moveCount >= 2;
    }
    return true;
  }

  bool get _canContinueAfterGameOver =>
      _isBotMode &&
      _engine.status.isGameOver &&
      _engine.winner != _humanColor &&
      _engine.moveCount >= 4 &&
      !_usedAdContinue;

  String get _difficultyLabel => _difficulty.label;

  @override
  void initState() {
    super.initState();
    _flipped = _isBotMode && _humanColor == PieceColor.black;
    _loadMatch();
  }

  Future<void> _loadMatch() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _prefs = prefs;
    final saved = ChessSave.read(prefs, widget.gameMode);
    if (saved != null) {
      setState(() {
        _engine = saved.engine;
        _flipped = saved.flipped;
        _usedAdContinue = saved.usedContinue;
        _hintMove = saved.hint;
        if (_hintMove case final hint?) {
          _selectedSquare = hint.from;
          _legalMovesFromSelected = _engine.legalMovesFor(hint.from);
        }
      });
    }
    if (_isBotsTurn) _playBotTurn();
  }

  ChessSave get _match =>
      ChessSave(_engine, _flipped, _usedAdContinue, _hintMove);

  void _saveMatch() {
    final prefs = _prefs;
    if (prefs == null) return;
    _match.write(prefs, widget.gameMode);
  }

  @override
  void dispose() {
    _worker.stop();
    _delay.cancel();
    super.dispose();
  }

  void _pauseSearch() {
    _delay.pause();
    _worker.stop();
    _cancelSearch();
  }

  void _cancelSearch() {
    _worker.cancelPending();
    if (_botThinking) {
      _gameGeneration++;
      _delay.cancel();
      setState(() => _botThinking = false);
    }
    if (_hintLoading) {
      _hintGeneration++;
      setState(() => _hintLoading = false);
    }
  }

  void _resumeSearch() {
    _delay.resume();
    if (_prefs != null && _isBotsTurn) _playBotTurn();
  }

  void _onSquareTap(BoardPos pos) {
    if (_prefs == null) return;
    if (_hintPromptOpen ||
        _botThinking ||
        _isBotsTurn ||
        _engine.status.isGameOver) {
      return;
    }

    // Check if tapped square is a legal destination for the selected piece.
    final matchingMoves = _legalMovesFromSelected
        .where((m) => m.to == pos)
        .toList();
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
    final chosen = await showGameplayDialog<ChessMove>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Promote Pawn'),
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        contentPadding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
        content: Wrap(
          alignment: WrapAlignment.center,
          spacing: 4,
          runSpacing: 8,
          children: promoMoves.map((move) {
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => Navigator.of(dialogContext).pop(move),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0D9B5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF4A3321),
                    width: 1.5,
                  ),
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
    if (!mounted || chosen == null) return;
    if (_delay.paused && !await _delay.wait(Duration.zero)) return;
    if (mounted) {
      _executeMove(chosen);
    }
  }

  bool get _canRequestHint =>
      _isBotMode &&
      !_engine.status.isGameOver &&
      !_botThinking &&
      !_isBotsTurn &&
      _hintMove == null &&
      !_hintPromptOpen &&
      !_hintLoading;

  Future<void> _requestHint() async {
    if (_prefs == null || !_canRequestHint) return;
    final request = ++_hintGeneration;
    setState(() => _hintLoading = true);

    try {
      final picker = widget.botMovePicker ?? _worker.choose;
      final move = await picker(
        _engine,
        _difficulty == GameDifficulty.extreme
            ? GameDifficulty.extreme
            : GameDifficulty.hard,
      );
      if (!mounted ||
          request != _hintGeneration ||
          _delay.paused ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final legalMoves = move == null
          ? const <ChessMove>[]
          : _engine.legalMovesFor(move.from);
      if (move == null || !legalMoves.contains(move)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No hint available for this position.')),
        );
        return;
      }

      setState(() {
        _hintLoading = false;
        _hintPromptOpen = true;
      });
      final accepted = await DialogHelper.showRewardPrompt(
        context,
        gameId: 'chess',
        reason: 'hint',
        message: 'Watch an ad to highlight a suggested move.',
      );
      if (!accepted || !mounted || request != _hintGeneration) return;

      setState(() {
        _hintMove = move;
        _selectedSquare = move.from;
        _legalMovesFromSelected = legalMoves;
      });
      _saveMatch();
    } catch (_) {
      if (mounted && request == _hintGeneration) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not find a hint. Try again.')),
        );
      }
    } finally {
      if (mounted && request == _hintGeneration) {
        setState(() {
          _hintPromptOpen = false;
          _hintLoading = false;
        });
      }
    }
  }

  void _clearHint() {
    if (_hintLoading) _worker.cancelPending();
    _hintGeneration++;
    _hintMove = null;
    _hintPromptOpen = false;
    _hintLoading = false;
  }

  void _executeMove(ChessMove move) {
    final moved = _engine.makeMove(move);
    if (!moved) return;

    setState(() {
      _selectedSquare = null;
      _legalMovesFromSelected = [];
      _clearHint();
    });
    _saveMatch();

    if (_engine.status.isGameOver) {
      _maybeShowGameOverDialog();
      return;
    }

    if (_isBotsTurn) {
      _playBotTurn();
    }
  }

  Future<void> _playBotTurn() async {
    if (!mounted ||
        _dialogOpen ||
        _delay.paused ||
        _botThinking ||
        !_isBotsTurn) {
      return;
    }

    final gen = _gameGeneration;
    setState(() => _botThinking = true);

    if (!await _delay.wait(const Duration(milliseconds: 220))) return;
    if (!mounted || gen != _gameGeneration) return;

    final picker = widget.botMovePicker ?? _worker.choose;
    ChessMove? candidate;
    try {
      candidate = await picker(_engine, _difficulty);
    } catch (_) {
      if (gen == _gameGeneration) _worker.stop();
    }
    if (!mounted || gen != _gameGeneration || _delay.paused || !_isBotsTurn) {
      return;
    }
    _botThinking = false;
    // Use the live engine's move, including capture, castling and EP flags.
    // A failed worker must never strand the match on the bot's turn.
    final legal = _engine.allLegalMoves();
    if (legal.isNotEmpty) {
      final botMove = legal.firstWhere(
        (m) => m == candidate,
        orElse: () => legal.first,
      );
      _engine.makeMove(botMove);
      _saveMatch();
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
      _clearHint();
      _gameOverDialogShown = false;
      _reviewingResult = false;
    });
    _saveMatch();
  }

  void _restartGame() {
    _worker.stop();
    _delay.cancel();
    _gameGeneration++;
    _botThinking = false;
    _clearHint();
    _gameOverDialogShown = false;
    _reviewingResult = false;
    _usedAdContinue = false;
    _engine.reset();
    _saveMatch();
    setState(() {
      _selectedSquare = null;
      _legalMovesFromSelected = [];
    });
    if (_isBotsTurn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _playBotTurn());
    }
  }

  Future<void> _confirmRestart() async {
    if (_prefs == null || _dialogOpen || !mounted) return;
    if (!_match.hasProgress) {
      _restartGame();
      return;
    }
    _dialogOpen = true;
    _cancelSearch();
    final confirmed = await showGameplayDialog<bool>(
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
    if (!mounted) return;
    if (confirmed == true) {
      _restartGame();
    } else if (_isBotsTurn) {
      _playBotTurn();
    }
  }

  Future<void> _watchAdToContinue() async {
    if (!_canContinueAfterGameOver) return;
    // Apply the rewind from the rewarded ad callback once ads are connected.
    setState(() {
      _usedAdContinue = true;
      _gameOverDialogShown = false;
      _reviewingResult = false;
      _selectedSquare = null;
      _legalMovesFromSelected = [];
      _clearHint();
      for (var i = 0; i < 4; i++) {
        _engine.undoMove();
      }
    });
    _saveMatch();
    if (_isBotsTurn) _playBotTurn();
  }

  void _maybeShowGameOverDialog() {
    if (_gameOverDialogShown || !_engine.status.isGameOver || !mounted) return;
    _gameOverDialogShown = true;

    final (title, message) = _resultText();
    final generation = _gameGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted ||
          generation != _gameGeneration ||
          !_engine.status.isGameOver) {
        return;
      }
      final wentHome = await showGameResultDialog(
        context: context,
        builder: (dialogContext, homeButton) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message),
              if (_canContinueAfterGameOver) ...[
                const SizedBox(height: 12),
                ContinueRewardButtons(
                  gameId: 'chess',
                  reason: 'continue_round',
                  onReward: () {
                    Navigator.of(dialogContext).pop();
                    _watchAdToContinue();
                  },
                ),
              ],
            ],
          ),
          actions: [
            homeButton,
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('View board'),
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
      if (!wentHome && mounted &&
          generation == _gameGeneration &&
          _canContinueAfterGameOver) {
        setState(() => _reviewingResult = true);
      }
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
    final checkedKingPos =
        _engine.status == ChessGameStatus.check ||
            _engine.status == ChessGameStatus.checkmate
        ? _engine.findKing(_engine.turn)
        : null;

    return GameLifecycle(
      gameId: 'chess',
      exitMessage: _match.hasProgress
          ? 'Your match is saved on this device. Resume it from Chess setup.'
          : 'Leave this chess match?',
      onPause: _pauseSearch,
      onResume: _resumeSearch,
      child: Scaffold(
        bottomNavigationBar: const GameplayBannerSpace(gameId: 'chess'),
        appBar: AppBar(
          title: Text(
            _isBotMode ? 'Chess • $_difficultyLabel' : 'Chess • 2P',
            overflow: TextOverflow.ellipsis,
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          actions: [
            if (_engine.status.isGameOver)
              IconButton(
                tooltip: 'Show result',
                icon: const Icon(Icons.emoji_events_outlined),
                onPressed: () {
                  _gameOverDialogShown = false;
                  _maybeShowGameOverDialog();
                },
              ),
            IconButton(
              tooltip: 'Flip board',
              icon: const Icon(Icons.swap_vert),
              onPressed: () {
                setState(() => _flipped = !_flipped);
                _saveMatch();
              },
            ),
            IconButton(
              tooltip: 'Undo move',
              icon: const Icon(Icons.undo),
              onPressed: _canUndoMove ? _undoMove : null,
            ),
            IconButton(
              tooltip: 'Restart',
              icon: const Icon(Icons.refresh),
              onPressed: _hintPromptOpen ? null : _confirmRestart,
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Reserve vertical room for status/hint header + 2 player strips + gaps.
              final maxBoardW = constraints.maxWidth - 16;
              final maxBoardH =
                  constraints.maxHeight - (_isBotMode ? 210 : 180);
              final boardSize = max(220.0, min(maxBoardW, maxBoardH));
              final freeSpace = max(
                0.0,
                constraints.maxHeight - boardSize - 110,
              );
              final boardGap = (freeSpace * 0.06).clamp(8.0, 12.0);

              return SingleChildScrollView(
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    if (_isBotMode)
                      SizedBox(
                        width: boardSize,
                        height: kMinInteractiveDimension,
                        child: _reviewingResult && _canContinueAfterGameOver
                            ? ContinueRewardButtons(
                                gameId: 'chess',
                                inline: true,
                                onReward: _watchAdToContinue,
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                spacing: 8,
                                children: [
                                  Flexible(child: _buildStatusChip()),
                                  if (!_engine.status.isGameOver)
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: boardSize * .47,
                                      ),
                                      child: _buildHintButton(),
                                    ),
                                ],
                              ),
                      )
                    else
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
                        hintMove: _hintMove,
                        flipped: _flipped,
                        onSquareTap: _onSquareTap,
                      ),
                    ),
                    SizedBox(height: boardGap),
                    _buildPlayerBar(bottomColor, boardSize),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHintButton() {
    final enabled = _canRequestHint;
    final hint = _hintMove;
    final label = hint != null
        ? '${hint.from.algebraic} → ${hint.to.algebraic}'
              '${hint.promotion == null ? '' : ' (${hint.promotion!.name})'}'
        : 'Hint';
    return OutlinedButton.icon(
      onPressed: enabled ? _requestHint : null,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: const Size(0, 38),
        tapTargetSize: MaterialTapTargetSize.padded,
        side: BorderSide(
          color: _hintMove != null
              ? const Color(0xFF0096C7)
              : (enabled ? Colors.deepPurple.shade300 : Colors.grey.shade300),
        ),
        backgroundColor: _hintMove != null
            ? const Color(0xFFE0F7FA)
            : Colors.transparent,
      ),
      icon: _hintLoading
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              Icons.lightbulb_outline,
              size: 16,
              color: _hintMove != null ? const Color(0xFF0077B6) : null,
            ),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: _hintMove != null ? const Color(0xFF0077B6) : null,
          ),
        ),
      ),
    );
  }

  Widget _buildStatusChip() {
    final isAlert =
        _engine.status == ChessGameStatus.check ||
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
          Flexible(
            child: Text(
              _statusBannerText(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isAlert ? Colors.red.shade800 : Colors.black87,
              ),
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
          width: 1.8,
        ),
      ),
      child: Row(
        children: [
          ChessPieceWidget(
            piece: ChessPiece(color: color, type: PieceType.king),
            size: 24,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              _playerName(color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                fontSize: 13.5,
              ),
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
