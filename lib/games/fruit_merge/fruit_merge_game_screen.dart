import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import '../../screens/game_help_screen.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/utils/dialog_helper.dart';
import '../../models/game_model.dart';
import '../../core/widgets/game_lifecycle.dart';
import '../../core/widgets/game_home_button.dart';
import '../../core/widgets/game_header_line.dart';
import 'orchard.dart';
import 'orchard_board.dart';

class FruitMergeGameScreen extends StatefulWidget {
  const FruitMergeGameScreen({super.key, this.gameMode});
  final GameModeModel? gameMode;
  @override
  State<FruitMergeGameScreen> createState() => _FruitMergeState();
}

class _FruitMergeState extends State<FruitMergeGameScreen>
    with WidgetsBindingObserver, GamePauseListener {
  static const keyBest = 'fruit_merge_best';
  static const keyRound = 'fruit_merge_round_v1';
  OrchardBoard? board;
  SharedPreferences? prefs;
  int best = 0;
  bool paused = false, dialog = false;
  bool viewingBoard = false;
  Timer? autosave;
  String? lastSnapshot;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final storage = await SharedPreferences.getInstance();
    if (!mounted) return;
    final saved = storage.getString(keyRound);
    if (saved != null) {
      try {
        final snapshot = jsonDecode(saved) as Map<String, dynamic>;
        final model = Orchard.restore(
          snapshot['orchard'] as Map<String, dynamic>,
        );
        board = OrchardBoard(
          model,
          changed,
          HapticFeedback.selectionClick,
          waitingForDrop: snapshot['waitingForDrop'] as bool,
        )..point((snapshot['aim'] as num) / 8);
        paused = !model.over;
        board!.active = !paused;
      } on Object {
        board = null;
      }
    }
    setState(() {
      prefs = storage;
      best = storage.getInt(keyBest) ?? 0;
    });
    changed();
    autosave = Timer.periodic(const Duration(seconds: 1), (_) => saveRound());
  }

  Future<void> saveRound() async {
    final game = board;
    final storage = prefs;
    if (game == null || storage == null) return;
    final snapshot = jsonEncode({
      'orchard': game.model.snapshot(),
      'aim': game.aim,
      'waitingForDrop': game.waitingForDrop,
    });
    if (snapshot == lastSnapshot) return;
    lastSnapshot = snapshot;
    if (!await storage.setString(keyRound, snapshot) &&
        lastSnapshot == snapshot) {
      lastSnapshot = null;
    }
  }

  void changed() {
    if (!mounted) return;
    final score = board?.model.score ?? 0;
    if (prefs != null && score > best) {
      best = score;
      prefs!.setInt(keyBest, best);
    }
    setState(() {});
    unawaited(saveRound());
  }

  void start() {
    viewingBoard = false;
    setState(() {
      paused = false;
      board = OrchardBoard(Orchard(), changed, HapticFeedback.selectionClick);
    });
    unawaited(saveRound());
  }

  void _returnToSetup() {
    if (board?.model.over != true) return;
    setState(() {
      board = null;
      viewingBoard = paused = false;
      lastSnapshot = null;
    });
    // A finished crate should not reopen over the Play screen on the next visit.
    unawaited(prefs!.remove(keyRound));
  }

  Future<void> restart() async {
    if (dialog) return;
    final wasPaused = paused;
    dialog = true;
    pause(true);
    final confirmed = await DialogHelper.showRestartConfirmation(
      context,
      message: 'Restart Fruit Merge and replace your saved round?',
    );
    dialog = false;
    if (!mounted) return;
    if (confirmed) {
      start();
    } else if (!wasPaused && !gameplayBlocked) {
      pause(false);
    }
  }

  void continueGame() {
    final previous = board;
    if (previous == null || !previous.model.canContinueAfterGameOver) return;
    previous.model.continueAfterGameOver();
    setState(() {
      paused = gameplayBlocked;
      board = OrchardBoard(
        previous.model,
        changed,
        HapticFeedback.selectionClick,
        waitingForDrop: true,
      )..point(previous.aim / 8);
      board!.active = !paused;
    });
    unawaited(saveRound());
  }

  Future<void> sweep(OrchardBoard game) async {
    if (paused || dialog || !game.model.canSweep) return;
    dialog = true;
    game.pauseEngine();
    try {
      final earned = await DialogHelper.showRewardPrompt(
        context,
        gameId: 'fruit_merge',
        reason: 'crate_sweep',
        title: 'Sweep the crate?',
        message:
            'Watch an ad to remove all blueberries, cherries and apricots.',
      );
      if (earned && mounted && identical(board, game)) {
        game.model.sweep();
        changed();
      }
    } finally {
      dialog = false;
      if (mounted && !paused && identical(board, game)) game.resumeEngine();
    }
  }

  void pause(bool value) {
    if (board == null) return;
    setState(() {
      paused = value;
      board!.active = !value;
      if (value) {
        board!.pauseEngine();
      } else {
        board!.resumeEngine();
      }
    });
  }

  @override
  void pauseForInterruption() {
    if (board != null && !board!.model.over) {
      pause(true);
      unawaited(saveRound());
    }
  }

  Future<void> leave() async {
    if (dialog) return;
    if (board != null && !board!.model.over) {
      dialog = true;
      pause(true);
      final exit = await DialogHelper.showExitConfirmation(
        context,
        message:
            'Leave Fruit Merge? Your round will be saved so you can resume later.',
      );
      dialog = false;
      if (!mounted || !exit) return;
    }
    await saveRound();
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    autosave?.cancel();
    unawaited(saveRound());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = board;
    final model = game?.model;
    if (game != null) game.reduced = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: game == null || model!.over,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leave();
      },
      child: Scaffold(
        bottomNavigationBar: game != null
            ? const GameplayBannerSpace(gameId: 'fruit_merge')
            : null,
        backgroundColor: const Color(0xfff9f4e6),
        appBar: AppBar(
          title: const Text('Fruit Merge'),
          leading: BackButton(onPressed: leave),
          actions: [
            if (viewingBoard && model?.over == true)
              IconButton(tooltip: 'Show result', icon: const Icon(Icons.emoji_events_outlined),
                onPressed: () => setState(() => viewingBoard = false)),
            if (game != null && !model!.over)
              IconButton(
                tooltip: 'Restart',
                onPressed: restart,
                icon: const Icon(Icons.refresh),
              ),
            if (game != null && !model!.over)
              IconButton(
                tooltip: 'Sweep small fruit',
                onPressed: !paused && model.canSweep ? () => sweep(game) : null,
                icon: const Text('🧹', style: TextStyle(fontSize: 22)),
              ),
            if (game == null || model!.over)
              const GameHelpButton('fruit_merge'),
            if (game != null && !model!.over)
              IconButton(
                tooltip: paused ? 'Resume' : 'Pause',
                onPressed: () => pause(!paused),
                icon: Icon(paused ? Icons.play_arrow : Icons.pause),
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: game == null
                  ? _roundPanel(model)
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: GameHeaderLine(
                            minimumHeight: 24,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 16,
                              children: [
                                Text('Score  ${model!.score}'),
                                Text('Best  $best'),
                                Semantics(
                                  label: 'Next fruit: ${names[model.next]}',
                                  excludeSemantics: true,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text('Next'),
                                      const SizedBox(width: 6),
                                      CustomPaint(
                                        size: const Size.square(24),
                                        painter: _NextFruitPreview(model.next),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: AspectRatio(
                              aspectRatio: 8 / 12,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  LayoutBuilder(
                                    builder: (context, box) => IgnorePointer(ignoring: model.over, child: GestureDetector(
                                      onTapUp: (d) {
                                        game.point(
                                          d.localPosition.dx / box.maxWidth,
                                        );
                                        game.drop();
                                      },
                                      onPanUpdate: (d) => game.point(
                                        d.localPosition.dx / box.maxWidth,
                                      ),
                                      onPanEnd: (_) => game.drop(),
                                      child: GameWidget(
                                        key: ObjectKey(game),
                                        game: game,
                                      ),
                                    )),
                                  ),
                                  if (model.over && !viewingBoard)
                                    ColoredBox(
                                      color: Colors.black54,
                                      child: Center(
                                        child: Card(child: _roundPanel(model)),
                                      ),
                                    )
                                  else if (paused)
                                    ColoredBox(
                                      color: const Color(0xbbf9f4e6),
                                      child: Center(
                                        child: FilledButton(
                                          onPressed: () => pause(false),
                                          child: const Text('Resume'),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Visibility(
                          visible: model.warning > 0 && !model.over,
                          maintainSize: true,
                          maintainAnimation: true,
                          maintainState: true,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Text(
                              'Crate full in ${(2 - model.warning).clamp(0, 2).toStringAsFixed(1)} s',
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _roundPanel(Orchard? model) {
    final game = board;
    return SingleChildScrollView(
      padding: EdgeInsets.all(game == null ? 24 : 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (game == null)
            CustomPaint(
              size: const Size(220, 108),
              painter: _HarvestArt(model?.largest),
            ),
          Text(
            game == null ? 'Orchard Combo Chase' : 'Crate full',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          Text(
            game == null
                ? 'Drop matching fruit together. Chain merges for extra points and clear pairs of jackfruit.'
                : 'Score ${model!.score}   ·   Largest fruit: ${names[model.largest]}',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text('Personal best  $best'),
          if (model?.canContinueAfterGameOver == true) ...[
            const SizedBox(height: 12),
            const Text(
              'Clear all small fruit and make room below the danger line.',
              textAlign: TextAlign.center,
            ),
            ContinueRewardButtons(
              gameId: 'fruit_merge',
              reason: 'continue_round',
              onReward: () {
                continueGame();
              },
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: prefs == null ? null : start,
            child: Text(game == null ? 'Play' : 'Play Again'),
          ),
          if (game != null)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => setState(() => viewingBoard = true),
                  child: const Text('View board'),
                ),
                GameHomeButton(onPressed: _returnToSetup),
              ],
            ),
        ],
      ),
    );
  }
}

class _NextFruitPreview extends CustomPainter {
  const _NextFruitPreview(this.tier);

  final int tier;

  @override
  void paint(Canvas canvas, Size size) {
    fruitArt(canvas, size.center(Offset.zero), 9, tier, 0);
  }

  @override
  bool shouldRepaint(_NextFruitPreview oldDelegate) => oldDelegate.tier != tier;
}

class _HarvestArt extends CustomPainter {
  _HarvestArt(this.tier);
  final int? tier;
  @override
  void paint(Canvas canvas, Size size) {
    if (tier != null) {
      fruitArt(canvas, const Offset(110, 56), 45, tier!, 0);
      return;
    }
    fruitArt(canvas, const Offset(54, 72), 22, 0, -.2);
    fruitArt(canvas, const Offset(84, 72), 22, 0, .15);
    fruitArt(canvas, const Offset(150, 64), 36, 1, .2);
  }

  @override
  bool shouldRepaint(_HarvestArt old) => old.tier != tier;
}
