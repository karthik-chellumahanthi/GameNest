/// Enum for game difficulty levels
enum GameDifficulty {
  easy,
  medium,
  hard,
  extreme;

  String get label => '${name[0].toUpperCase()}${name.substring(1)}';
}

/// Enum for game modes
enum GameMode { friendMode, botMode }

/// Model representing a game available in the app
class GameModel {
  final String id;
  final String title;
  final String description;
  final String emoji;
  final String? iconAsset;
  final bool supportsMultiplayer;
  final bool supportsBot;

  const GameModel({
    required this.id,
    required this.title,
    required this.description,
    required this.emoji,
    this.iconAsset,
    this.supportsMultiplayer = true,
    this.supportsBot = true,
  });
}

/// Model for game mode selection
class GameModeModel {
  final GameMode mode;
  final GameDifficulty? difficulty;
  final bool playAsWhite;

  const GameModeModel({
    required this.mode,
    this.difficulty,
    this.playAsWhite = true,
  });
}
