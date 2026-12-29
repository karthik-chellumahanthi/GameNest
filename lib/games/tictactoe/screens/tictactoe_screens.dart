import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../controllers/tictactoe_controller.dart';
import '../models/tictactoe_models.dart';
import '../widgets/tictactoe_widgets.dart';
import '../../../core/utils/dialog_helper.dart';
import '../../../core/widgets/game_lifecycle.dart';
import '../../../core/widgets/game_home_button.dart';

/// Main TicTacToe Game Screen
class TicTacToeGameScreen extends StatefulWidget {
  const TicTacToeGameScreen({super.key});

  @override
  State<TicTacToeGameScreen> createState() => _TicTacToeGameScreenState();
}

class _TicTacToeGameScreenState extends State<TicTacToeGameScreen> {
  bool viewingBoard = false;
  @override
  Widget build(BuildContext context) {
    final controller = context.read<TicTacToeController>();
    final roundEnded = context.select<TicTacToeController, bool>(
      (controller) => controller.gameStatus != GameStatus.playing,
    );
    return GameLifecycle(
      gameId: 'tictactoe',
      exitMessage: roundEnded
          ? 'This round is complete. Return to setup?'
          : 'This round won’t be saved. Exit the game?',
      onPause: controller.delay.pause,
      onResume: controller.delay.resume,
      child: Scaffold(
        bottomNavigationBar: const GameplayBannerSpace(gameId: 'tictactoe'),
        appBar: AppBar(
          title: const Text('TicTacToe'),
          centerTitle: true,
          elevation: 0,
          leading: const BackButton(),
          actions: [
            if (roundEnded && viewingBoard)
              TextButton(
                onPressed: () => setState(() => viewingBoard = false),
                child: const Text('Show result', style: TextStyle(color: Colors.white)),
              ),
            IconButton(
              tooltip: 'Restart',
              icon: const Icon(Icons.refresh),
              onPressed: () async {
                final restart = await DialogHelper.showRestartConfirmation(
                  context,
                );
                if (restart && context.mounted) {
                  setState(() => viewingBoard = false);
                  controller.restartGame();
                }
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
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const TicTacToeBoardWidget(),
                      if (roundEnded && !viewingBoard)
                        Card(
                          elevation: 6,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FilledButton(
                                  onPressed: controller.restartGame,
                                  child: const Text('Play again'),
                                ),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 8,
                                  children: [
                                    TextButton(
                                      onPressed: () => setState(() => viewingBoard = true),
                                      child: const Text('View board'),
                                    ),
                                    const GameHomeButton(),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
