import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
// ludo_game_screen.dart
//
// Top-level game screen. Owns the LudoController, drives the bot's
// "roll then pick a move" loop with small delays so bot turns feel
// natural, and renders the board + dice + turn/status UI.

import 'dart:math';

import 'package:flutter/material.dart';
import '../../core/utils/game_delay.dart';
import '../../core/utils/dialog_helper.dart';
import '../../core/widgets/game_lifecycle.dart';
import '../../core/widgets/game_home_button.dart';
import 'ludo_models.dart';
import 'ludo_controller.dart';
import 'ludo_board.dart';
import 'ludo_motion.dart';
import 'dice_widget.dart';
import 'ludo_save.dart';

class LudoGameScreen extends StatefulWidget {
  const LudoGameScreen({
    super.key,
    required this.players,
    required this.teamMode,
    required this.teams,
    this.random,
    this.match,
    this.save,
  });

  final List<LudoPlayer> players;
  final bool teamMode;
  final List<Team> teams;
  final Random? random;
  final LudoController? match;
  final LudoSave? save;

  @override
  State<LudoGameScreen> createState() => _LudoGameScreenState();
}

class _LudoGameScreenState extends State<LudoGameScreen>
    with SingleTickerProviderStateMixin {
  late LudoController controller;
  late LudoLayout _layout;
  late final AnimationController _travel;
  LudoMotion? _motion;
  final diceCtrl = DiceWidgetController();
  bool _busy = false; // guards against overlapping bot/animation actions
  final _delay = GameDelay();
  int _gameGeneration = 0; // invalidates stale async waits across restarts
  bool _winDialogShown = false;
  bool _confirmationDialogOpen = false;
  bool _saveFailed = false;
  int _saveRevision = 0;

  Future<void> _saveMatch() async {
    final save = widget.save;
    if (save == null) return;
    final revision = ++_saveRevision;
    bool saved;
    try {
      saved = await save.write(controller);
    } catch (_) {
      saved = false;
    }
    final failed = !saved;
    if (mounted && revision == _saveRevision && _saveFailed != failed) {
      setState(() => _saveFailed = failed);
    }
  }

  @override
  void initState() {
    super.initState();
    _travel = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status != AnimationStatus.completed) return;
        setState(() => _motion = null);
        _handleTurn();
      });
    _initController();
  }

  void _initController() {
    _gameGeneration++;
    _busy = false;
    _winDialogShown = false;
    controller = widget.match ?? LudoController(
      players: widget.players,
      teamMode: widget.teamMode,
      teams: widget.teams,
      random: widget.random,
    );
    _layout = LudoLayout(controller);
    controller.addListener(_onControllerChanged);
    _saveMatch();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // A saved roll with no playable coin can be between the spin and
      // the automatic pass. Complete it once instead of allowing a reroll.
      if (controller.diceRolledThisTurn && controller.validMoveCoinIds.isEmpty) {
        controller.passTurnAfterNoMove();
      } else {
        _handleTurn();
      }
    });
  }

  void _restartGame() {
    _delay.cancel();
    _travel.reset();
    _motion = null;
    _gameGeneration++;
    _busy = false;
    _winDialogShown = false;
    diceCtrl.reset();
    controller.restart();
  }

  @override
  void dispose() {
    _delay.cancel();
    _travel.dispose();
    controller.removeListener(_onControllerChanged);
    controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    _saveMatch();
    final next = LudoLayout(controller);
    final motion = LudoMotion.between(_layout, next);
    setState(() {
      _layout = next;
      _motion = motion;
    });
    if (motion != null) {
      _travel.duration = motion.duration;
      _travel.reset();
      if (!_delay.paused && !_confirmationDialogOpen) _travel.forward();
      return;
    }
    _handleTurn();
  }

  void _handleTurn() {
    if (_motion != null || _delay.paused || _confirmationDialogOpen) return;
    if (controller.status == GameStatus.gameOver) {
      if (!_winDialogShown) {
        _winDialogShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _showWinDialog());
      }
      return;
    }
    if (controller.releaseOfferCount > 0) {
      _offerRelease();
    } else {
      _maybeTakeBotTurn();
    }
  }

  Future<void> _offerRelease() async {
    if (!mounted ||
        _busy ||
        _delay.paused ||
        _confirmationDialogOpen ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final count = controller.releaseOfferCount;
    if (count == 0) return;
    final gen = _gameGeneration;
    _confirmationDialogOpen = true;
    final coins = count == 1 ? 'one coin' : 'two coins';
    final accept = await DialogHelper.showRewardPrompt(
      context,
      gameId: 'ludo',
      reason: 'release_coins',
      title: 'Release $coins?',
      message:
          'Watch an ad to place $coins on your start square, then roll as usual.',
    );
    _confirmationDialogOpen = false;
    if (mounted && gen == _gameGeneration) {
      controller.answerReleaseOffer(accept);
    }
  }

  Future<void> _maybeTakeBotTurn() async {
    if (_busy) return;
    if (controller.status == GameStatus.gameOver) return;
    if (!controller.isCurrentPlayerBot) return;

    final gen = _gameGeneration;
    _busy = true;
    if (!await _delay.wait(const Duration(milliseconds: 600))) return;
    if (!mounted || gen != _gameGeneration) return;

    if (!controller.diceRolledThisTurn) {
      final value = controller.rollDice(autoAdvanceOnNoMove: false);
      await diceCtrl.spinTo(value);
      if (!mounted || gen != _gameGeneration) return;
      if (_delay.paused && !await _delay.wait(Duration.zero)) return;
      if (!await _delay.wait(const Duration(milliseconds: 250))) return;
      if (!mounted || gen != _gameGeneration) return;
    }

    if (controller.validMoveCoinIds.isNotEmpty) {
      final coinId = controller.chooseBotMove();
      if (!await _delay.wait(const Duration(milliseconds: 300))) return;
      if (!mounted || gen != _gameGeneration) return;
      // Clear _busy before mutating controller so synchronous listeners
      // can immediately schedule a bonus roll or next bot's turn.
      _busy = false;
      controller.playCoin(coinId);
      return;
    }

    // No legal moves: keep the rolled face visible briefly, then advance turn.
    if (!await _delay.wait(const Duration(milliseconds: 450))) return;
    if (!mounted || gen != _gameGeneration) return;
    _busy = false;
    controller.passTurnAfterNoMove();
  }

  Future<void> _onDiceTap() async {
    if (_busy || _motion != null || _delay.paused || _confirmationDialogOpen) return;
    if (controller.diceRolledThisTurn) return;
    if (controller.isCurrentPlayerBot) return;
    if (controller.status == GameStatus.gameOver) return;

    final gen = _gameGeneration;
    _busy = true;
    final value = controller.rollDice(autoAdvanceOnNoMove: false);
    await diceCtrl.spinTo(value);
    if (!mounted || gen != _gameGeneration) return;
    if (_delay.paused && !await _delay.wait(Duration.zero)) return;

    if (controller.validMoveCoinIds.isEmpty) {
      if (!await _delay.wait(const Duration(milliseconds: 650))) return;
      if (!mounted || gen != _gameGeneration) return;
      _busy = false;
      controller.passTurnAfterNoMove();
      return;
    }
    _busy = false;
  }

  void _onCoinTap(LudoCoin coin) {
    if (_busy || _motion != null || _delay.paused || _confirmationDialogOpen) return;
    if (controller.status == GameStatus.gameOver) return;
    if (controller.isCurrentPlayerBot) return;
    if (!controller.validMoveCoinIds.contains(coin.id)) return;
    final owner = controller.players.firstWhere((p) => p.coins.contains(coin));
    if (owner != controller.currentPlayer) return;
    controller.playCoin(coin.id);
  }

  void _showWinDialog() {
    if (!mounted || controller.winnersOrder.isEmpty) return;
    final winnerLabel = widget.teamMode
        ? widget.teams
              .firstWhere((t) => t.id == controller.winnersOrder.first)
              .name
        : controller.players
              .firstWhere((p) => p.id == controller.winnersOrder.first)
              .displayName;
    showGameResultDialog(
      context: context,
      builder: (dialogContext, homeButton) => AlertDialog(
        scrollable: true,
        title: const Text('🎉 Game Over'),
        content: Text('$winnerLabel wins the game!'),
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
            child: const Text('Restart'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmAction({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    if (_confirmationDialogOpen || !mounted) return false;
    _confirmationDialogOpen = true;
    final confirmed = await showGameplayDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              confirmLabel,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    _confirmationDialogOpen = false;
    return confirmed == true;
  }

  Future<void> _confirmRestart() async {
    if (_confirmationDialogOpen) return;
    _travel.stop();
    final shouldRestart = await _confirmAction(
      title: 'Restart Game?',
      message:
          'Start over with the same players? This replaces your saved match.',
      confirmLabel: 'Restart',
    );
    if (!mounted) return;
    if (shouldRestart) {
      _restartGame();
    } else {
      _resumeTurn();
    }
  }

  void _resumeTurn() {
    if (_delay.paused || _confirmationDialogOpen) return;
    if (_motion != null) {
      _travel.forward();
    } else {
      _handleTurn();
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _motion?.player ?? controller.currentPlayer;
    final color = kPlayerColors[current.color]!;

    return GameLifecycle(
      gameId: 'ludo',
      exitMessage: controller.status == GameStatus.gameOver
          ? 'This match is complete. Return to player setup?'
          : _saveFailed ? 'Could not save your latest turn. Leave anyway?'
          : widget.save == null ? null
          : 'Your match is saved on this device. Choose Resume match in Ludo to continue.',
      onPause: () {
        _delay.pause();
        _travel.stop();
      },
      onResume: () {
        _delay.resume();
        _resumeTurn();
      },
      child: Scaffold(
        bottomNavigationBar: const GameplayBannerSpace(gameId: 'ludo'),
        appBar: AppBar(
          title: const Text('Ludo'),
          actions: [
            if (controller.status == GameStatus.gameOver && _motion == null)
              IconButton(tooltip: 'Show result', icon: const Icon(Icons.emoji_events_outlined), onPressed: _showWinDialog),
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
              final maxBoardW = constraints.maxWidth - 16;
              final maxBoardH = constraints.maxHeight - 200;
              final boardSize = (maxBoardW < maxBoardH ? maxBoardW : maxBoardH)
                  .clamp(240.0, 900.0)
                  .toDouble();
              final freeSpace = (constraints.maxHeight - boardSize - 134).clamp(
                0.0,
                400.0,
              );
              final turnGap = (freeSpace * 0.06).clamp(8.0, 14.0);
              final diceGap = (freeSpace * 0.10).clamp(10.0, 22.0);

              return SingleChildScrollView(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Visibility(
                        visible:
                            controller.diceRolledThisTurn &&
                            controller.validMoveCoinIds.isEmpty,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: Text(
                          'No valid moves — passing turn',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ),
                    _buildTurnIndicator(current, color),
                    SizedBox(height: turnGap),
                    Center(
                      child: LudoBoard(
                        controller: controller,
                        motion: _motion,
                        progress: _travel,
                        boardSize: boardSize,
                        onCoinTap: _onCoinTap,
                      ),
                    ),
                    SizedBox(height: diceGap),
                    _buildDiceArea(current, color),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTurnIndicator(LudoPlayer current, Color color) {
    final teamLabel = widget.teamMode
        ? widget.teams.firstWhere((t) => t.playerIds.contains(current.id)).name
        : null;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          CircleAvatar(backgroundColor: color, radius: 12),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              teamLabel != null
                  ? "${current.displayName}'s turn  •  $teamLabel"
                  : "${current.displayName}'s turn",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
          if (current.type == PlayerType.bot)
            const Icon(Icons.smart_toy, size: 18)
          else
            const Icon(Icons.person, size: 18),
        ],
      ),
    );
  }

  Widget _buildDiceArea(LudoPlayer current, Color color) {
    final canRollNow =
        _motion == null &&
        !controller.diceRolledThisTurn &&
        !controller.isCurrentPlayerBot &&
        controller.status != GameStatus.gameOver;
    return Column(
      children: [
        DiceWidget(
          initialValue: controller.diceValue,
          controller: diceCtrl,
          color: color,
          enabled: canRollNow,
          onTap: _onDiceTap,
        ),
        const SizedBox(height: 6),
        Text(
          _motion != null
              ? 'Moving…'
              : controller.isCurrentPlayerBot
              ? 'Bot is thinking…'
              : controller.diceRolledThisTurn
              ? 'Tap a highlighted coin to move'
              : 'Tap the dice to roll',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
