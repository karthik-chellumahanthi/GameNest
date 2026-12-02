enum EmojiPopDifficulty {
  normal(
    label: 'Normal',
    baseSpeed: 135,
    baseSpawnRateSeconds: 1.1,
    minSpawnRateSeconds: 0.55,
    bombChance: 0.06,
    doubleSpawnChance: 0.15,
    swayChance: 0.20,
    emojiSize: 50,
  ),
  hard(
    label: 'Hard',
    baseSpeed: 180,
    baseSpawnRateSeconds: 0.85,
    minSpawnRateSeconds: 0.42,
    bombChance: 0.11,
    doubleSpawnChance: 0.30,
    swayChance: 0.40,
    emojiSize: 46,
  ),
  extreme(
    label: 'Extreme',
    baseSpeed: 230,
    baseSpawnRateSeconds: 0.65,
    minSpawnRateSeconds: 0.32,
    bombChance: 0.15,
    doubleSpawnChance: 0.45,
    swayChance: 0.65,
    emojiSize: 42,
  );

  final String label;
  final double baseSpeed;
  final double baseSpawnRateSeconds;
  final double minSpawnRateSeconds;
  final double bombChance;
  final double doubleSpawnChance;
  final double swayChance;
  final double emojiSize;

  const EmojiPopDifficulty({
    required this.label,
    required this.baseSpeed,
    required this.baseSpawnRateSeconds,
    required this.minSpawnRateSeconds,
    required this.bombChance,
    required this.doubleSpawnChance,
    required this.swayChance,
    required this.emojiSize,
  });
}

enum EmojiType {
  apple('🍎', 10, false),
  burger('🍔', 10, false),
  balloon('🎈', 10, false),
  star('⭐', 20, false),
  ice('❄️', 5, false),
  bomb('💣', 0, true),
  heart('💖', 50, false);

  final String icon;
  final int points;
  final bool isHazard;

  const EmojiType(this.icon, this.points, this.isHazard);
}

class EmojiObject {
  late double x;
  late double y;
  late EmojiType type;
  late double speed;
  late double baseSpeed;
  final double baseX;
  final double speedFactor;
  final double swayAmplitude;
  final double swayFrequency;
  final double swayPhase;
  double ageSeconds = 0;
  bool isTapped = false;
  bool hasActivatedPowerUp = false;
  DateTime spawnTime = DateTime.now();

  EmojiObject({
    required this.x,
    required this.y,
    required this.type,
    required this.speed,
    this.speedFactor = 1.0,
    this.swayAmplitude = 0.0,
    this.swayFrequency = 0.0,
    this.swayPhase = 0.0,
  }) : baseX = x {
    baseSpeed = speed;
  }

  void updateSpeed(double newSpeed) {
    speed = newSpeed;
  }

  void resetSpeed() {
    speed = baseSpeed;
  }
}

class GameState {
  int score = 0;
  int lives = 3;
  int combo = 0;
  bool isGameOver = false;
  bool isPaused = false;
  double speedMultiplier = 1.0;
  int consecutiveCatches = 0;

  void reset() {
    score = 0;
    lives = 3;
    combo = 0;
    isGameOver = false;
    isPaused = false;
    speedMultiplier = 1.0;
    consecutiveCatches = 0;
  }
}

class PowerUpState {
  bool isActive = false;
  EmojiType type = EmojiType.star;
  late DateTime startTime;
  late Duration duration;

  void activate(EmojiType powerUpType) {
    type = powerUpType;
    startTime = DateTime.now();
    isActive = true;

    switch (powerUpType) {
      case EmojiType.star:
        duration = const Duration(seconds: 5);
        break;
      case EmojiType.ice:
        duration = const Duration(seconds: 3);
        break;
      default:
        duration = Duration.zero;
    }
  }

  bool isExpired() {
    return DateTime.now().difference(startTime) > duration;
  }

  double getTimeRemaining() {
    final elapsed = DateTime.now().difference(startTime).inMilliseconds / 1000;
    final remaining = duration.inMilliseconds / 1000 - elapsed;
    return remaining > 0 ? remaining : 0;
  }
}
