import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/game_model.dart';
import '../../../core/utils/constants.dart';
import '../../../core/utils/dialog_helper.dart';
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
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Memory Game'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () async {
            final shouldExit = await DialogHelper.showExitConfirmation(context);
            if (shouldExit && context.mounted) {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: ChangeNotifierProvider<MemoryController>.value(
        value: _controller,
        child: Column(
          children: [
            // Scoreboard
            _buildScoreboard(context),
            // Turn indicator
            _buildTurnIndicator(context),
            // Game grid
            Expanded(child: _buildGameGrid(context)),
            // Control buttons
            _buildControlButtons(context),
          ],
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
                canFlip: controller.canFlip,
              );
            },
          ),
        );
      },
    );
  }

  /// Build control buttons (restart, back, etc)
  Widget _buildControlButtons(BuildContext context) {
    return Consumer<MemoryController>(
      builder: (context, controller, _) {
        // Show game over dialog if game is finished
        if (controller.gameOver) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showGameOverDialog(context, controller);
          });
        }

        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.home),
                label: const Text('Home'),
                onPressed: () =>
                    Navigator.popUntil(context, (route) => route.isFirst),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Restart'),
                onPressed: () => controller.restartGame(),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Show game over dialog with results
  void _showGameOverDialog(BuildContext context, MemoryController controller) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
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
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              controller.restartGame();
            },
            child: const Text('Play Again'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.popUntil(context, (route) => route.isFirst),
            child: const Text('Home'),
          ),
        ],
      ),
    );
  }
}
