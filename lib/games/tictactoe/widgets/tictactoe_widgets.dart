import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/tictactoe_models.dart';
import '../controllers/tictactoe_controller.dart';

/// Main TicTacToe game board widget
class TicTacToeBoardWidget extends StatelessWidget {
  const TicTacToeBoardWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<TicTacToeController>(
      builder: (context, controller, _) {
        final boardState = controller.getBoardState();

        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: AspectRatio(
            aspectRatio: 1.0,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.black, width: 3),
                borderRadius: BorderRadius.circular(12),
              ),
              child: GridView.builder(
                padding: const EdgeInsets.all(0),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 1.0,
                  mainAxisSpacing: 0,
                  crossAxisSpacing: 0,
                ),
                itemCount: 9,
                itemBuilder: (context, index) {
                  return TicTacToeCellWidget(
                    position: index,
                    state: boardState[index],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Individual cell widget
class TicTacToeCellWidget extends StatelessWidget {
  final int position;
  final CellState state;

  const TicTacToeCellWidget({
    super.key,
    required this.position,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.read<TicTacToeController>().playMove(position),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black, width: 2),
        ),
        child: Center(
          child: Text(
            _getCellText(),
            style: const TextStyle(
              fontSize: 48,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
        ),
      ),
    );
  }

  String _getCellText() {
    switch (state) {
      case CellState.x:
        return 'X';
      case CellState.o:
        return 'O';
      case CellState.empty:
        return '';
    }
  }
}

/// Score board widget showing both players' scores
class ScoreBoard extends StatelessWidget {
  const ScoreBoard({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<TicTacToeController>(
      builder: (context, controller, _) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _PlayerScoreCard(
                name: controller.playerX.name,
                symbol: 'X',
                wins: controller.playerX.wins,
                isActive:
                    controller.currentTurn == CellState.x &&
                    controller.gameStatus == GameStatus.playing,
                color: Colors.blue,
              ),
              Column(
                children: [
                  Text(
                    'Games: ${controller.stats.totalGames}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Draws: ${controller.stats.draws}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
              _PlayerScoreCard(
                name: controller.playerO.name,
                symbol: 'O',
                wins: controller.playerO.wins,
                isActive:
                    controller.currentTurn == CellState.o &&
                    controller.gameStatus == GameStatus.playing,
                color: Colors.red,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Individual player score card
class _PlayerScoreCard extends StatelessWidget {
  final String name;
  final String symbol;
  final int wins;
  final bool isActive;
  final Color color;

  const _PlayerScoreCard({
    required this.name,
    required this.symbol,
    required this.wins,
    required this.isActive,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive ? color : Colors.grey,
          width: isActive ? 3 : 1,
        ),
        color: isActive
            ? color.withValues(alpha: 0.1)
            : Colors.grey.withValues(alpha: 0.05),
      ),
      child: Column(
        children: [
          Text(
            symbol,
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            name,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            '$wins',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Game status display widget
class GameStatusDisplay extends StatelessWidget {
  const GameStatusDisplay({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<TicTacToeController>(
      builder: (context, controller, _) {
        String statusText = '';
        Color statusColor = Colors.black;

        switch (controller.gameStatus) {
          case GameStatus.playing:
            statusText = "${controller.getCurrentPlayerName()}'s Turn";
            statusColor = Colors.blue;
            break;
          case GameStatus.xWins:
            statusText = '${controller.playerX.name} Wins! 🎉';
            statusColor = Colors.green;
            break;
          case GameStatus.oWins:
            statusText = '${controller.playerO.name} Wins! 🎉';
            statusColor = Colors.green;
            break;
          case GameStatus.draw:
            statusText = "It's a Draw! 🤝";
            statusColor = Colors.orange;
            break;
        }

        return Text(
          statusText,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: statusColor,
          ),
        );
      },
    );
  }
}

/// Control buttons widget
class GameControlButtons extends StatelessWidget {
  final VoidCallback onRestart;
  final VoidCallback onNewSeries;

  const GameControlButtons({
    super.key,
    required this.onRestart,
    required this.onNewSeries,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<TicTacToeController>(
      builder: (context, controller, _) {
        final isGameOver = controller.gameStatus != GameStatus.playing;

        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (isGameOver)
                ElevatedButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: const Text('Restart'),
                  onPressed: onRestart,
                ),
              ElevatedButton.icon(
                icon: const Icon(Icons.home),
                label: const Text('Home'),
                onPressed: () =>
                    Navigator.popUntil(context, (route) => route.isFirst),
              ),
            ],
          ),
        );
      },
    );
  }
}
