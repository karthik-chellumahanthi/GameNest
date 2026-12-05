import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../controllers/tictactoe_controller.dart';
import '../widgets/tictactoe_widgets.dart';
import '../../../core/utils/dialog_helper.dart';
import '../../../core/widgets/game_lifecycle.dart';

/// Main TicTacToe Game Screen
class TicTacToeGameScreen extends StatelessWidget {
  const TicTacToeGameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.read<TicTacToeController>();
    return GameLifecycle(
      onPause: controller.delay.pause,
      onResume: controller.delay.resume,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('TicTacToe'),
          centerTitle: true,
          elevation: 0,
          leading: const BackButton(),
          actions: [
            IconButton(
              tooltip: 'Restart',
              icon: const Icon(Icons.refresh),
              onPressed: () async {
                final restart = await DialogHelper.showRestartConfirmation(
                  context,
                );
                if (restart && context.mounted) controller.restartGame();
              },
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              // Score board
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16.0),
                child: ScoreBoard(),
              ),
              // Game status
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8.0),
                child: GameStatusDisplay(),
              ),
              // Game board
              const Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: TicTacToeBoardWidget(),
                ),
              ),
              const SizedBox(height: 64),
            ],
          ),
        ),
      ),
    );
  }
}
