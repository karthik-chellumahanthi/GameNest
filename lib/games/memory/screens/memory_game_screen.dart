import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/game_model.dart';
import '../../../core/utils/constants.dart';
import '../../../core/utils/dialog_helper.dart';
import '../../../core/widgets/game_lifecycle.dart';
import '../../../core/widgets/game_home_button.dart';
import '../controllers/memory_controller.dart';
import '../widgets/memory_card_widget.dart';

/// Memory Game Screen
/// Full game interface with scoreboard, game grid, and controls
class MemoryGameScreen extends StatefulWidget {
  final GameModeModel gameMode;

  const MemoryGameScreen({super.key, required this.gameMode});

  @override
  State<MemoryGameScreen> createState() => _MemoryGameScreenState();
}

class _MemoryGameScreenState extends State<MemoryGameScreen> {
  late MemoryController _controller;
  bool _restartPromptOpen = false;
  bool _resultShown = false;

  @override
  void initState() {
    super.initState();
    _controller = MemoryController();

    // Initialize game
    final isBot = widget.gameMode.mode == GameMode.botMode;
    final botDifficulty = _getDifficultyLevel(widget.gameMode.difficulty);

    _controller.initGame(
      player1Name: 'You',
      player2Name: isBot ? 'Bot' : 'Player 2',
      isPlayer2Bot: isBot,
      botDifficulty: botDifficulty,
    );
    _controller.addListener(_onGameChanged);
  }

  /// Convert GameDifficulty enum to bot level (0=easy, 1=medium, 2=hard)
  int _getDifficultyLevel(GameDifficulty? difficulty) {
    switch (difficulty) {
      case GameDifficulty.easy:
        return 0;
      case GameDifficulty.medium:
        return 1;
      case GameDifficulty.hard:
        return 2;
      default:
        return 0;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onGameChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirmRestart() async {
    if (_restartPromptOpen) return;
    _restartPromptOpen = true;
    final restart = await DialogHelper.showRestartConfirmation(context);
    if (!mounted) return;
    _restartPromptOpen = false;
    if (restart) {
      _controller.restartGame();
    } else {
      _onGameChanged();
    }
  }

  void _onGameChanged() {
    if (!_controller.gameOver) {
      _resultShown = false;
      return;
    }
    if (_resultShown || _restartPromptOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _resultShown ||
          _restartPromptOpen ||
          !_controller.gameOver ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      _resultShown = true;
      _showGameOverDialog(context, _controller);
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return GameLifecycle(
      gameId: 'memory',
      exitMessage: 'Leave Memory Game? Unfinished rounds won’t be saved.',
      onPause: controller.delay.pause,
      onResume: controller.delay.resume,
      child: Scaffold(
        bottomNavigationBar: const GameplayBannerSpace(gameId: 'memory'),
        appBar: AppBar(
          title: const Text('Memory Game'),
          leading: const BackButton(),
          actions: [
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) => controller.gameOver
                  ? IconButton(tooltip: 'Show result', icon: const Icon(Icons.emoji_events_outlined),
                      onPressed: () => _showGameOverDialog(context, controller))
                  : const SizedBox.shrink(),
            ),
            IconButton(
              tooltip: 'Restart',
              onPressed: _confirmRestart,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: ChangeNotifierProvider<MemoryController>.value(
          value: _controller,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                // Scoreboard
                _buildScoreboard(context),
                // Turn indicator
                _buildTurnIndicator(context),
                // Game grid
                Expanded(child: _buildGameGrid(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Build scoreboard showing both players' scores
  Widget _buildScoreboard(BuildContext context) {
    return Consumer<MemoryController>(
      builder: (context, controller, _) {
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildPlayerScore(
                name: controller.player1.name,
                score: controller.player1.score,
                isActive: controller.isPlayer1Turn,
              ),
              const SizedBox(width: 16),
              _buildPlayerScore(
                name: controller.player2.name,
                score: controller.player2.score,
                isActive: !controller.isPlayer1Turn,
              ),
            ],
          ),
        );
      },
    );
  }

  /// Build individual player score card
  Widget _buildPlayerScore({
    required String name,
    required int score,
    required bool isActive,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isActive ? Colors.deepPurple : Colors.grey,
            width: isActive ? 3 : 1,
          ),
          color: isActive
              ? Colors.deepPurple.withValues(alpha: 0.1)
              : Colors.grey.withValues(alpha: 0.1),
        ),
        child: Column(
          children: [
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Text(
              '$score',
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.deepPurple,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Build turn indicator
  Widget _buildTurnIndicator(BuildContext context) {
    return Consumer<MemoryController>(
      builder: (context, controller, _) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Text(
            controller.getTurnIndicator(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: Colors.deepPurple,
            ),
          ),
        );
      },
    );
  }

  /// Build the game grid with memory cards
  Widget _buildGameGrid(BuildContext context) {
    return Consumer<MemoryController>(
      builder: (context, controller, _) {
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: AppConstants.memoryGridSize,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: controller.cards.length,
            itemBuilder: (context, index) {
              return MemoryCardWidget(
                card: controller.cards[index],
                onTap: () => controller.flipCard(index),
                canFlip: controller.canFlip && controller.humanTurn,
              );
            },
          ),
        );
      },
    );
  }

  /// Show game over dialog with results
  void _showGameOverDialog(BuildContext context, MemoryController controller) {
    showGameResultDialog(
      context: context,
      builder: (context, homeButton) => AlertDialog(
        scrollable: true,
        title: const Text('Game Over!'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            if (controller.winner == 'Tie')
              const Text(
                "It's a Tie!",
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.amber,
                ),
              )
            else
              Text(
                '${controller.winner} Wins! 🎉',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.deepPurple,
                ),
              ),
            const SizedBox(height: 24),
            Text(
              '${controller.player1.name}: ${controller.player1.score}',
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              '${controller.player2.name}: ${controller.player2.score}',
              style: const TextStyle(fontSize: 16),
            ),
          ],
        ),
        actions: [
          homeButton,
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              controller.restartGame();
            },
            child: const Text('Play Again'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('View board'),
          ),
        ],
      ),
    );
  }
}
