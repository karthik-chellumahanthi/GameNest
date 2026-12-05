import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'models.dart';

class EmojiPopGame extends ChangeNotifier {
  late GameState gameState;
  late PowerUpState powerUpState;
  late List<EmojiObject> activeEmojis;

  final EmojiPopDifficulty difficulty;
  late double screenWidth;
  late double screenHeight;
  Timer? _gameLoop;

  late double baseSpawnRate; // seconds between spawns
  late double baseEmojiSpeed; // pixels per second
  double speedIncreaseInterval = 30; // seconds before speed increase
  double speedIncreaseAmount = 1.1; // 10% increase

  double _elapsedPlaySeconds = 0;
  double _nextSpeedIncreaseAt = 30;
  double _spawnAccumulator = 0;
  int frameCount = 0;
  int targetFPS = 60;

  late Random random;

  EmojiPopGame({
    required this.screenWidth,
    required this.screenHeight,
    this.difficulty = EmojiPopDifficulty.normal,
    Random? random,
  }) {
    gameState = GameState();
    powerUpState = PowerUpState();
    activeEmojis = [];
    this.random = random ?? Random();
    baseSpawnRate = difficulty.baseSpawnRateSeconds;
    baseEmojiSpeed = difficulty.baseSpeed;
  }

  /// Current spawn interval in seconds, scaling down as speedMultiplier rises.
  double get currentSpawnInterval => max(
    difficulty.minSpawnRateSeconds,
    baseSpawnRate / gameState.speedMultiplier,
  );

  bool _usedContinue = false;
  bool get canContinueAfterGameOver => gameState.isGameOver && !_usedContinue;

  void continueAfterGameOver() {
    if (!canContinueAfterGameOver) return;
    _usedContinue = true;
    activeEmojis.clear();
    _spawnAccumulator = 0;
    gameState.lives = 1;
    gameState.isPaused = true;
    gameState.isGameOver = false;
    notifyListeners();
  }

  void startGame() {
    _usedContinue = false;
    _gameLoop?.cancel();
    gameState.reset();
    powerUpState = PowerUpState();
    activeEmojis.clear();
    _elapsedPlaySeconds = 0;
    _nextSpeedIncreaseAt = speedIncreaseInterval;
    _spawnAccumulator = 0;
    frameCount = 0;

    _startLoop();

    // Spawn initial wave immediately
    _spawnWave();

    notifyListeners();
  }

  void _startLoop() {
    _gameLoop = Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => update(.016),
    );
  }

  void stopGame() {
    _gameLoop?.cancel();
    _gameLoop = null;
  }

  void update(double deltaTime) {
    if (gameState.isGameOver || gameState.isPaused) return;

    frameCount++;
    _elapsedPlaySeconds += deltaTime;
    _spawnAccumulator += deltaTime;

    // Increase difficulty every 30s of active play time
    if (_elapsedPlaySeconds >= _nextSpeedIncreaseAt) {
      gameState.speedMultiplier *= speedIncreaseAmount;
      _nextSpeedIncreaseAt += speedIncreaseInterval;
    }

    // Check and deactivate expired power-ups
    if (powerUpState.isActive) powerUpState.elapsedSeconds += deltaTime;
    if (powerUpState.isActive && powerUpState.isExpired()) {
      powerUpState.isActive = false;
    }

    // Dynamic spawn rate scaling
    final spawnInterval = currentSpawnInterval;
    if (_spawnAccumulator >= spawnInterval) {
      _spawnAccumulator -= spawnInterval;
      _spawnWave(notify: false);
    }

    final halfSize = difficulty.emojiSize / 2;
    final minX = halfSize;
    final maxX = max(halfSize, screenWidth - halfSize);

    // Update emoji positions
    for (var emoji in List.from(activeEmojis)) {
      if (emoji.isTapped) {
        activeEmojis.remove(emoji);
        continue;
      }

      emoji.ageSeconds += deltaTime;

      // Calculate speed based on difficulty variance and active power-ups
      double currentSpeed =
          baseEmojiSpeed * gameState.speedMultiplier * emoji.speedFactor;

      if (powerUpState.isActive &&
          powerUpState.type == EmojiType.ice &&
          !emoji.hasActivatedPowerUp) {
        currentSpeed *= 0.5; // Slow down by 50%
      }

      // Update vertical and optional horizontal sway position
      emoji.y += currentSpeed * deltaTime;
      if (emoji.swayAmplitude > 0) {
        final nextX =
            emoji.baseX +
            sin(emoji.ageSeconds * emoji.swayFrequency + emoji.swayPhase) *
                emoji.swayAmplitude;
        emoji.x = nextX.clamp(minX, maxX);
      }

      // Check if emoji reached bottom
      if (emoji.y >= screenHeight) {
        if (emoji.type.isHazard) {
          // Bomb reached bottom - ignore
          activeEmojis.remove(emoji);
        } else {
          // Regular emoji missed
          gameState.lives--;
          gameState.consecutiveCatches = 0;
          activeEmojis.remove(emoji);

          if (gameState.lives <= 0) {
            gameState.isGameOver = true;
            stopGame();
            break;
          }
        }
      }
    }

    notifyListeners();
  }

  void _spawnWave({bool notify = true}) {
    final first = spawnEmoji(notify: notify);
    if (first == null || first.type == EmojiType.bomb) return;
    if (random.nextDouble() < difficulty.doubleSpawnChance) {
      spawnEmoji(allowBomb: false, notify: notify);
    }
  }

  EmojiObject? spawnEmoji({bool allowBomb = true, bool notify = true}) {
    if (gameState.isGameOver || gameState.isPaused) return null;

    final size = difficulty.emojiSize;
    final halfSize = size / 2;
    final usableWidth = max(1.0, screenWidth - size);

    // Avoid spawning a bomb if another emoji is already near the top band,
    // and keep bombs separated from catchable emojis.
    final nearTop = activeEmojis.where((e) => e.y < size * 1.5).toList();
    final hasTopBomb = nearTop.any((e) => e.type == EmojiType.bomb);
    final type = _getRandomEmojiType(allowBomb: allowBomb && !hasTopBomb);

    double x = random.nextDouble() * usableWidth + halfSize;
    if (nearTop.isNotEmpty) {
      final minSep = type == EmojiType.bomb ? size * 1.6 : size * 1.2;
      for (var attempt = 0; attempt < 8; attempt++) {
        final candidate = random.nextDouble() * usableWidth + halfSize;
        final tooClose = nearTop.any((e) => (e.x - candidate).abs() < minSep);
        if (!tooClose) {
          x = candidate;
          break;
        }
      }
    }

    // Bonus items fall slightly faster; regular/hazards vary 0.85x..1.35x
    final isBonus = type == EmojiType.star || type == EmojiType.heart;
    final speedFactor = isBonus
        ? 1.15 + random.nextDouble() * 0.25
        : 0.85 + random.nextDouble() * 0.50;

    final hasSway = random.nextDouble() < difficulty.swayChance;
    final swayAmplitude = hasSway ? 18.0 + random.nextDouble() * 24.0 : 0.0;
    final swayFrequency = hasSway ? 2.0 + random.nextDouble() * 2.0 : 0.0;
    final swayPhase = hasSway ? random.nextDouble() * 2 * pi : 0.0;

    final emoji = EmojiObject(
      x: x,
      y: -size,
      type: type,
      speed: baseEmojiSpeed,
      speedFactor: speedFactor,
      swayAmplitude: swayAmplitude,
      swayFrequency: swayFrequency,
      swayPhase: swayPhase,
    );

    activeEmojis.add(emoji);
    if (notify) {
      notifyListeners();
    }
    return emoji;
  }

  EmojiType _getRandomEmojiType({bool allowBomb = true}) {
    final rand = random.nextDouble();
    final bombCutoff = allowBomb ? difficulty.bombChance : 0.0;
    final heartCutoff = bombCutoff + 0.015;
    final iceCutoff = heartCutoff + 0.025;
    final starCutoff = iceCutoff + 0.045;

    if (rand < bombCutoff) return EmojiType.bomb;
    if (rand < heartCutoff) return EmojiType.heart;
    if (rand < iceCutoff) return EmojiType.ice;
    if (rand < starCutoff) return EmojiType.star;

    final regularRange = 1.0 - starCutoff;
    final regularFrac = (rand - starCutoff) / regularRange;
    if (regularFrac < 0.64) return EmojiType.apple;
    if (regularFrac < 0.84) return EmojiType.burger;
    return EmojiType.balloon;
  }

  void tapEmoji(EmojiObject emoji) {
    if (emoji.isTapped || gameState.isGameOver || gameState.isPaused) return;

    emoji.isTapped = true;
    final isStarActive =
        powerUpState.isActive &&
        !powerUpState.isExpired() &&
        powerUpState.type == EmojiType.star;
    final scoreMultiplier = isStarActive ? 2 : 1;

    // Handle different emoji types
    switch (emoji.type) {
      case EmojiType.bomb:
        gameState.isGameOver = true;
        stopGame();
        break;

      case EmojiType.star:
        gameState.consecutiveCatches++;
        gameState.score +=
            emoji.type.points *
            max<int>(1, gameState.speedMultiplier.toInt()) *
            scoreMultiplier;
        powerUpState.activate(EmojiType.star);
        break;

      case EmojiType.ice:
        gameState.consecutiveCatches++;
        gameState.score += emoji.type.points * scoreMultiplier;
        powerUpState.activate(EmojiType.ice);
        emoji.hasActivatedPowerUp = true;
        break;

      case EmojiType.heart:
        gameState.consecutiveCatches++;
        gameState.lives = min(gameState.lives + 1, 3);
        gameState.score += emoji.type.points * scoreMultiplier;
        break;

      default:
        gameState.consecutiveCatches++;
        gameState.score += emoji.type.points * scoreMultiplier;
    }

    // Update combo
    if (gameState.consecutiveCatches >= 5) {
      gameState.combo = gameState.consecutiveCatches ~/ 5;
    } else {
      gameState.combo = 0;
    }

    notifyListeners();
  }

  void pauseGame() {
    if (gameState.isGameOver) return;
    gameState.isPaused = !gameState.isPaused;
    if (gameState.isPaused) {
      stopGame();
    } else {
      _startLoop();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    stopGame();
    super.dispose();
  }
}
