import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../controllers/tictactoe_controller.dart';
import '../widgets/tictactoe_widgets.dart';
import '../../../core/utils/dialog_helper.dart';

/// Main TicTacToe Game Screen
class TicTacToeGameScreen extends StatelessWidget {
  final VoidCallback? onBackToSetup;

  const TicTacToeGameScreen({super.key, this.onBackToSetup});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldExit = await DialogHelper.showExitConfirmation(context);
        if (shouldExit && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('TicTacToe'),
          centerTitle: true,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () async {
              final shouldExit = await DialogHelper.showExitConfirmation(
                context,
              );
              if (shouldExit && context.mounted) {
                Navigator.pop(context);
              }
            },
          ),
        ),
        body: Column(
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
            const Expanded(child: TicTacToeBoardWidget()),
            // Control buttons
            GameControlButtons(
              onRestart: () =>
                  context.read<TicTacToeController>().restartGame(),
              onNewSeries: () =>
                  Navigator.popUntil(context, (route) => route.isFirst),
            ),
          ],
        ),
      ),
    );
  }
}
