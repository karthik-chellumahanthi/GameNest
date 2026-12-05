import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import '../../screens/game_help_screen.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/utils/dialog_helper.dart';
import '../../models/game_model.dart';
import 'orchard.dart';
import 'orchard_board.dart';

class FruitMergeGameScreen extends StatefulWidget {
  const FruitMergeGameScreen({super.key, this.gameMode});
  final GameModeModel? gameMode;
  @override
  State<FruitMergeGameScreen> createState() => _FruitMergeState();
}

class _FruitMergeState extends State<FruitMergeGameScreen>
    with WidgetsBindingObserver {
  static const keyBest = 'fruit_merge_best';
  OrchardBoard? board;
  SharedPreferences? prefs;
  int best = 0;
  bool paused = false, dialog = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  Future<void> load() async {
    final storage = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      prefs = storage;
      best = storage.getInt(keyBest) ?? 0;
    });
    changed();
  }

  void changed() {
    if (!mounted) return;
    final score = board?.model.score ?? 0;
    if (prefs != null && score > best) {
      best = score;
      prefs!.setInt(keyBest, best);
    }
    setState(() {});
  }

  void start() {
    setState(() {
      paused = false;
      board = OrchardBoard(Orchard(), changed, HapticFeedback.selectionClick);
    });
  }

  void continueGame() {
    final previous = board;
    if (previous == null || !previous.model.canContinueAfterGameOver) return;
    previous.model.continueAfterGameOver();
    setState(() {
      paused = false;
      board = OrchardBoard(
        previous.model,
        changed,
        HapticFeedback.selectionClick,
        waitingForDrop: true,
      )..point(previous.aim / 8);
    });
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) pause(true);
  }

  Future<void> leave() async {
    if (dialog) return;
    if (board != null && !board!.model.over) {
      dialog = true;
      pause(true);
      final exit = await DialogHelper.showExitConfirmation(context);
      dialog = false;
      if (!mounted || !exit) return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
        backgroundColor: const Color(0xfff9f4e6),
        appBar: AppBar(
          title: const Text('Fruit Merge'),
          leading: BackButton(onPressed: leave),
          actions: [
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
              child: game == null || model!.over
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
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
                              'Clear the overflowing fruit and keep your score.',
                              textAlign: TextAlign.center,
                            ),
                            ContinueRewardButtons(onReward: () { continueGame(); }),
                          ],
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: start,
                            child: Text(game == null ? 'Play' : 'Play Again'),
                          ),
                          if (game != null)
                            TextButton(
                              onPressed: leave,
                              child: const Text('Back to Games'),
                            ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 16,
                            children: [
                              Text('Score  ${model.score}'),
                              Text('Best  $best'),
                              Text('Next  ${names[model.next]}'),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: AspectRatio(
                              aspectRatio: 8 / 12,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  LayoutBuilder(
                                    builder: (context, box) => GestureDetector(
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
                                    ),
                                  ),
                                  if (paused)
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
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(
                            model.warning > 0
                                ? 'Crate full in ${(2 - model.warning).clamp(0, 2).toStringAsFixed(1)} s'
                                : 'Tap to drop · Drag to aim',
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
