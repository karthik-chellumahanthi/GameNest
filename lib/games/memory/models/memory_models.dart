/// Memory card model
/// Represents a single card in the memory game
class MemoryCard {
  final int id;
  final String emoji;
  bool isFlipped = false;
  bool isMatched = false;

  MemoryCard({required this.id, required this.emoji});

  /// Toggle card flip state
  void toggleFlip() {
    isFlipped = !isFlipped;
  }

  /// Mark card as matched
  void markAsMatched() {
    isMatched = true;
    isFlipped = false;
  }
}

/// Memory game player model
class MemoryPlayer {
  final String name;
  int score = 0;
  bool isBot = false;
  int botLevel = 0; // 0 = easy, 1 = medium, 2 = hard

  MemoryPlayer({required this.name, this.isBot = false, this.botLevel = 0});

  /// Increment player score
  void addPoint() {
    score++;
  }

  /// Reset score
  void resetScore() {
    score = 0;
  }
}
