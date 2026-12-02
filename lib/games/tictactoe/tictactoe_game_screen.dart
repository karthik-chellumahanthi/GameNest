import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'models/tictactoe_models.dart';
import 'controllers/tictactoe_controller.dart';
import 'screens/tictactoe_screens.dart';
import '../../models/game_model.dart';

/// TicTacToe Game Screen - Entry point
/// Receives mode and difficulty from GameModeScreen via arguments
class TicTacToeScreen extends StatelessWidget {
  const TicTacToeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Extract mode and difficulty from navigation arguments
    final args = ModalRoute.of(context)?.settings.arguments as GameModeModel?;

    final isPlayingWithBot = args?.mode == GameMode.botMode;
    final botDifficulty = _mapDifficultyToBotDifficulty(args?.difficulty);

    return ChangeNotifierProvider(
      create: (_) {
        final controller = TicTacToeController();
        // Initialize game immediately with received mode and difficulty
        controller.initGame(
          withBot: isPlayingWithBot,
          botDiff: botDifficulty,
          playerXName: 'You',
          playerOName: isPlayingWithBot ? 'Bot' : 'Player O',
        );
        return controller;
      },
      child: const TicTacToeGameScreen(),
    );
  }

  /// Map GameDifficulty to BotDifficulty
  static BotDifficulty _mapDifficultyToBotDifficulty(
    GameDifficulty? difficulty,
  ) {
    switch (difficulty) {
      case GameDifficulty.easy:
        return BotDifficulty.easy;
      case GameDifficulty.medium:
        return BotDifficulty.medium;
      case GameDifficulty.hard:
        return BotDifficulty.hard;
      default:
        return BotDifficulty.easy;
    }
  }
}
