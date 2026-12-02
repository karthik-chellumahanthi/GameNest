import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/game_model.dart';
import 'controllers/sudoku_controller.dart';
import 'screens/sudoku_screens.dart';

/// Sudoku Game Screen - Entry point for Sudoku game
class SudokuGameScreen extends StatelessWidget {
  final GameModeModel gameMode;

  const SudokuGameScreen({super.key, required this.gameMode});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => SudokuController(),
      child: const SudokuDifficultyScreen(),
    );
  }
}
