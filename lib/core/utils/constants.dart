/// Application-wide constants
class AppConstants {
  // Game titles and descriptions
  static const String memoryGameTitle = 'Memory Game';
  static const String memoryGameDescription = 'Match pairs of cards';

  static const String chessTitle = 'Chess';
  static const String chessDescription = 'Classic chess game';

  static const String sudokuTitle = 'Sudoku';
  static const String sudokuDescription = 'Logic puzzle game';

  static const String fruitMergeTitle = 'Fruit Merge';
  static const String fruitMergeDescription = 'Merge fruits to score';

  static const String tictactoeTitle = 'TicTacToe';
  static const String tictactoeDescription = 'Classic TicTacToe game';

  static const String emojiPopTitle = 'Emoji Pop';
  static const String emojiPopDescription = 'Catch falling emojis';

  static const String ludoTitle = 'Ludo';
  static const String ludoDescription = 'Classic board game with team modes';

  // Game modes
  static const String playWithFriend = 'Play with Friend';
  static const String playWithBot = 'Play with Bot';

  // Difficulty levels
  static const String easyDifficulty = 'Easy';
  static const String mediumDifficulty = 'Medium';
  static const String hardDifficulty = 'Hard';

  // Memory game settings
  static const int memoryGridSize = 4; // 4x4 grid = 16 cards
  static const int memoryPairs = 8;
  static const Duration cardFlipDuration = Duration(milliseconds: 400);
  static const Duration cardHideDuration = Duration(milliseconds: 1000);

  // Emojis for memory game
  static const List<String> memoryEmojis = [
    '🎮',
    '🎯',
    '🎲',
    '🎪',
    '🎨',
    '🎭',
    '🎬',
    '🎤',
  ];

  // UI spacing
  static const double paddingSmall = 8.0;
  static const double paddingMedium = 16.0;
  static const double paddingLarge = 24.0;

  // Border radius
  static const double borderRadiusSmall = 8.0;
  static const double borderRadiusMedium = 12.0;
  static const double borderRadiusLarge = 16.0;
}
