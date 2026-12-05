import 'package:flutter/material.dart';
import '../models/game_model.dart';
import '../core/utils/constants.dart';

import '../games/arcade/catalog.dart';

/// GameManager is responsible for:
/// - Managing all available games
/// - Handling game navigation
/// - Providing game data to screens
///
/// This service is the central hub for game management.
/// To add a new game:
/// 1. Create a new folder in /games/{game_name}/
/// 2. Implement your game screens and logic
/// 3. Add the game to the availableGames list below
/// 4. Create a game screen widget and update the route handling
class GameManager {
  static final GameManager _instance = GameManager._internal();

  factory GameManager() {
    return _instance;
  }

  GameManager._internal();

  /// List of all available games
  /// Add new games here to register them in the app
  final List<GameModel> availableGames = [
    const GameModel(
      id: 'memory',
      title: AppConstants.memoryGameTitle,
      description: AppConstants.memoryGameDescription,
      emoji: '🧠',
      supportsMultiplayer: true,
      supportsBot: true,
    ),
    const GameModel(
      id: 'tictactoe',
      title: AppConstants.tictactoeTitle,
      description: AppConstants.tictactoeDescription,
      emoji: '⭕',
      supportsMultiplayer: true,
      supportsBot: true,
    ),
    const GameModel(
      id: 'sudoku',
      title: AppConstants.sudokuTitle,
      description: AppConstants.sudokuDescription,
      emoji: '🔢',
      supportsMultiplayer: false,
      supportsBot: false,
    ),
    const GameModel(
      id: 'fruit_merge',
      title: AppConstants.fruitMergeTitle,
      description: AppConstants.fruitMergeDescription,
      emoji: '🍎',
      supportsMultiplayer: false,
      supportsBot: false,
    ),
    const GameModel(
      id: 'chess',
      title: AppConstants.chessTitle,
      description: AppConstants.chessDescription,
      emoji: '♟️',
      supportsMultiplayer: true,
      supportsBot: true,
    ),
    const GameModel(
      id: 'emoji_pop',
      title: AppConstants.emojiPopTitle,
      description: AppConstants.emojiPopDescription,
      emoji: '🍔💣',
      supportsMultiplayer: false,
      supportsBot: false,
    ),
    const GameModel(
      id: 'ludo',
      title: AppConstants.ludoTitle,
      description: AppConstants.ludoDescription,
      emoji: '🎲', // Or 🏁
      supportsMultiplayer: true,
      supportsBot: true,
    ),
    for (final game in arcadeGames)
      GameModel(
        id: game.id,
        title: game.title,
        description: game.description,
        emoji: game.emoji,
        iconAsset: game.iconAsset,
        supportsMultiplayer: game.multiplayer,
        supportsBot: game.settings['Mode']!.any(
          (mode) => mode.endsWith('computer'),
        ),
      ),
  ];

  /// Get all available games
  List<GameModel> getAvailableGames() => availableGames;

  /// Get a specific game by ID
  GameModel? getGameById(String gameId) {
    try {
      return availableGames.firstWhere((game) => game.id == gameId);
    } catch (e) {
      return null;
    }
  }

  /// Navigate to a game screen
  /// This method handles the routing logic for different games
  static void navigateToGame(
    BuildContext context,
    String gameId,
    GameModeModel gameMode,
  ) {
    if (arcadeGames.any((game) => game.id == gameId)) {
      Navigator.pushNamed(context, '/$gameId');
      return;
    }
    switch (gameId) {
      case 'memory':
        Navigator.pushNamed(context, '/memory', arguments: gameMode);
        break;
      case 'chess':
        Navigator.pushNamed(context, '/chess', arguments: gameMode);
        break;
      case 'sudoku':
        Navigator.pushNamed(context, '/sudoku', arguments: gameMode);
        break;
      case 'fruit_merge':
        Navigator.pushNamed(context, '/fruit_merge', arguments: gameMode);
        break;
      case 'ludo':
        Navigator.pushNamed(context, '/ludo', arguments: gameMode);
        break;
      case 'tictactoe':
        Navigator.pushNamed(context, '/tictactoe', arguments: gameMode);
        break;
      default:
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Game not found')));
    }
  }
}
