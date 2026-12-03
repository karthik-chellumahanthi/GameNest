import 'package:flutter/material.dart';
import '../core/widgets/game_card.dart';
import '../services/game_manager.dart';
import '../models/game_model.dart';
import '../games/emoji_pop/emoji_pop_game.dart';
import '../games/ludo/player_setup_screen.dart';
import 'game_mode_screen.dart';

import '../games/arcade/catalog.dart';

/// Home Screen - Displays all available games in a grid
/// Users can tap on any game to select it
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final gameManager = GameManager();
    final games = gameManager.getAvailableGames();

    return Scaffold(
      appBar: AppBar(title: const Text('GameNest'), elevation: 0),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: ((MediaQuery.sizeOf(context).width - 36) / 2)
                .clamp(
                  208.0 * MediaQuery.textScalerOf(context).scale(1),
                  double.infinity,
                )
                .toDouble(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: games.length,
          itemBuilder: (context, index) {
            final game = games[index];
            return GameCard(
              title: game.title,
              description: game.description,
              emoji: game.emoji,
              onTap: () => _handleGameTap(context, game),
            );
          },
        ),
      ),
    );
  }

  /// Handle game card tap - navigate appropriately based on game type
  void _handleGameTap(BuildContext context, GameModel game) {
    if (arcadeGames.any((spec) => spec.id == game.id)) {
      Navigator.pushNamed(context, '/${game.id}');
      return;
    }
    // For single-player games, go directly to game screen
    if (!game.supportsMultiplayer && !game.supportsBot) {
      if (game.id == 'sudoku') {
        Navigator.pushNamed(context, '/sudoku');
      } else if (game.id == 'fruit_merge') {
        Navigator.pushNamed(context, '/fruit_merge');
      } else if (game.id == 'emoji_pop') {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => EmojiPopGame()),
        );
      }
      return;
    }

    if (game.id == 'ludo') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PlayerSetupScreen()),
      );
      return;
    }

    // For other multiplayer games, show mode selection screen
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => GameModeScreen(game: game)),
    );
  }
}
