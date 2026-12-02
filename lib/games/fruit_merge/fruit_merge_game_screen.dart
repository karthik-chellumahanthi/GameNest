import 'package:flutter/material.dart';
import '../../../models/game_model.dart';
import '../../../core/utils/dialog_helper.dart';

/// Fruit Merge Game Screen - Placeholder
class FruitMergeGameScreen extends StatelessWidget {
  final GameModeModel? gameMode;

  const FruitMergeGameScreen({super.key, this.gameMode});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fruit Merge'),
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
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('🍎', style: TextStyle(fontSize: 64)),
            const SizedBox(height: 24),
            const Text(
              'Fruit Merge Game',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 32),
            const Text(
              'Coming Soon!',
              style: TextStyle(
                fontSize: 20,
                color: Colors.grey,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Back'),
            ),
          ],
        ),
      ),
    );
  }
}
