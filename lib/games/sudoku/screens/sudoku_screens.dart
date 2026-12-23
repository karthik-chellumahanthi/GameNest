import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:flutter/material.dart';
import 'package:game_nest/core/utils/dialog_helper.dart';
import '../../../screens/game_help_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../controllers/sudoku_controller.dart';
import '../widgets/sudoku_widgets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/game_lifecycle.dart';

/// Sudoku main screen - shows difficulty selection or game based on state
class SudokuDifficultyScreen extends StatefulWidget {
  const SudokuDifficultyScreen({super.key});

  @override
  State<SudokuDifficultyScreen> createState() => _SudokuDifficultyState();
}

class _SudokuDifficultyState extends State<SudokuDifficultyScreen> {
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _prefs = prefs);
    });
  }

  String _description(String difficulty, String fallback) {
    final prefs = _prefs;
    if (prefs == null) return fallback;
    final saved = SudokuController.savedRoundLevel(prefs, difficulty);
    return saved == null ? fallback : 'Resume level $saved';
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SudokuController>(
      builder: (context, controller, _) {
        // If no level started, show difficulty selection
        if (!controller.started) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Sudoku Game'),
              actions: const [GameHelpButton('sudoku')],
              centerTitle: true,
              elevation: 0,
            ),
            body: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Select Difficulty',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 50),
                    _DifficultyButton(
                      label: 'Easy',
                      description: _description('Easy', '35 empty cells\nEasier puzzles'),
                      onPressed: () => _startGame(context, 'Easy'),
                      color: Colors.green,
                    ),
                    const SizedBox(height: 20),
                    _DifficultyButton(
                      label: 'Medium',
                      description: _description('Medium', '45 empty cells\nBalanced puzzles'),
                      onPressed: () => _startGame(context, 'Medium'),
                      color: Colors.orange,
                    ),
                    const SizedBox(height: 20),
                    _DifficultyButton(
                      label: 'Hard',
                      description: _description('Hard', '55 empty cells\nChallenging puzzles'),
                      onPressed: () => _startGame(context, 'Hard'),
                      color: Colors.red,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        // Otherwise show the game screen
        return const SudokuGameScreenGame();
      },
    );
  }

  void _startGame(BuildContext context, String difficulty) async {
    final controller = context.read<SudokuController>();
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    if (!context.mounted || controller.started) return;
    controller.startOrResume(prefs, difficulty);
  }
}

/// Difficulty button widget
class _DifficultyButton extends StatelessWidget {
  final String label;
  final String description;
  final VoidCallback onPressed;
  final Color color;

  const _DifficultyButton({
    required this.label,
    required this.description,
    required this.onPressed,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: 250,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.2),
          border: Border.all(color: color, width: 2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Main Sudoku game screen
class SudokuGameScreenGame extends StatefulWidget {
  const SudokuGameScreenGame({super.key});

  @override
  State<SudokuGameScreenGame> createState() => _SudokuGameState();
}

class _SudokuGameState extends State<SudokuGameScreenGame> {
  bool viewingBoard = false;
  @override
  Widget build(BuildContext context) {
    final controller = context.read<SudokuController>();
    return GameLifecycle(
      gameId: 'sudoku',
      exitMessage: controller.gameOver
          ? 'Leave this finished puzzle?'
          : 'Your puzzle is saved on this device. Choose ${controller.getDifficulty()} to resume level ${controller.getCurrentLevel()}.',
      onPause: controller.pause,
      onResume: controller.resume,
      child: Scaffold(
        bottomNavigationBar: const GameplayBannerSpace(gameId: 'sudoku'),
        appBar: AppBar(
          title: Text(
            'Level ${context.watch<SudokuController>().getCurrentLevel()}',
          ),
          centerTitle: true,
          leading: const BackButton(),
        ),
        body: Consumer<SudokuController>(
          builder: (context, sudokuController, _) {
            final finished = sudokuController.levelComplete || sudokuController.gameOver;
            return SafeArea(
              top: false,
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final width = bounds.maxWidth.clamp(0.0, 520.0);
                  final compact = bounds.maxHeight < 560;
                  final gridWidth = (bounds.maxHeight -
                          250 * MediaQuery.textScalerOf(context).scale(1))
                      .clamp(216.0, 520.0);
                  return Align(
                    alignment: finished ? Alignment.center : Alignment.topCenter,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: width,
                        child: finished
                            ? Column(mainAxisSize: MainAxisSize.min, children: [
                                if (viewingBoard)
                                  const IgnorePointer(child: SudokuGridWidget())
                                else if (sudokuController.levelComplete)
                                  _LevelCompleteScreen(controller: sudokuController)
                                else
                                  _GameOverScreen(controller: sudokuController),
                                TextButton.icon(
                                  onPressed: () => setState(() => viewingBoard = !viewingBoard),
                                  icon: Icon(viewingBoard ? Icons.emoji_events_outlined : Icons.visibility_outlined),
                                  label: Text(viewingBoard ? 'Show result' : 'View board'),
                                ),
                              ])
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _GameHeader(controller: sudokuController, compact: compact),
                                  ConstrainedBox(
                                    constraints: BoxConstraints(maxWidth: gridWidth),
                                    child: const SudokuGridWidget(),
                                  ),
                                  const SudokuNumberPad(),
                                ],
                              ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Game header with timer and hearts
class _GameHeader extends StatelessWidget {
  final SudokuController controller;

  final bool compact;
  const _GameHeader({required this.controller, required this.compact});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(compact ? 6 : 16),
      color: Colors.grey[100],
      child: Wrap(
        alignment: WrapAlignment.spaceAround,
        spacing: 8,
        runSpacing: 4,
        children: [
          Column(
            children: [
              Text('Level', style: TextStyle(color: Colors.grey[600])),
              Text(
                '${controller.getCurrentLevel()}/100',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryColor,
                ),
              ),
            ],
          ),
          Column(
            children: [
              Text('Time', style: TextStyle(color: Colors.grey[600])),
              Text(
                controller.getTimerString(),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue,
                ),
              ),
            ],
          ),
          Column(
            children: [
              Text('Hearts', style: TextStyle(color: Colors.grey[600])),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(3, (index) {
                  return Icon(
                    Icons.favorite,
                    color: index < controller.hearts ? Colors.red : Colors.grey,
                    size: 20,
                  );
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Level complete screen
class _LevelCompleteScreen extends StatelessWidget {
  final SudokuController controller;

  const _LevelCompleteScreen({required this.controller});

  @override
  Widget build(BuildContext context) {
    final canContinue = controller.getCurrentLevel() < 100;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 80),
          const SizedBox(height: 20),
          Text(
            'Level Complete!',
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _ScoreRow(label: 'Time', value: controller.getTimerString()),
                const SizedBox(height: 12),
                _ScoreRow(
                  label: 'Mistakes',
                  value: controller.player.totalMistakes.toString(),
                ),
                const SizedBox(height: 12),
                _ScoreRow(
                  label: 'Score',
                  value: controller.player.score.toString(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 40),
          Wrap(
            alignment: WrapAlignment.center,
            runSpacing: 8,
            children: [
              ElevatedButton(
                onPressed: () {
                  controller.restartLevel();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
                child: const Text('Retry'),
              ),
              const SizedBox(width: 20),
              if (canContinue)
                ElevatedButton(
                  onPressed: () {
                    controller.nextLevel();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                  ),
                  child: const Text('Next Level'),
                ),
            ],
          ),
          if (!canContinue) ...[
            const SizedBox(height: 20),
            const Text(
              'Congratulations! You completed all 100 levels!',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.green,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Game over screen (no hearts left)
class _GameOverScreen extends StatelessWidget {
  final SudokuController controller;

  const _GameOverScreen({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.cancel, color: Colors.red, size: 80),
          const SizedBox(height: 20),
          Text(
            'Game Over!',
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),
          const Text('You ran out of hearts!', style: TextStyle(fontSize: 16)),
          if (controller.canContinueAfterGameOver) ...[
            const SizedBox(height: 12),
            const Text('Restore one heart and keep your puzzle progress.'),
            ContinueRewardButtons(
              gameId: 'sudoku',
              reason: 'continue_round',
              onReward: () {
                controller.continueAfterGameOver();
              },
            ),
          ],
          const SizedBox(height: 40),
          Wrap(
            alignment: WrapAlignment.center,
            runSpacing: 8,
            children: [
              ElevatedButton(
                onPressed: () {
                  Navigator.of(context).pop();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.grey,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
                child: const Text('Back'),
              ),
              const SizedBox(width: 20),
              ElevatedButton(
                onPressed: () {
                  controller.restartLevel();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Score row widget
class _ScoreRow extends StatelessWidget {
  final String label;
  final String value;

  const _ScoreRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 16, color: Colors.grey[700])),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryColor,
          ),
        ),
      ],
    );
  }
}
