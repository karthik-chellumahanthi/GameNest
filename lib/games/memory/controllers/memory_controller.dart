import '../../../core/utils/game_delay.dart';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../../core/utils/constants.dart';
import '../models/memory_models.dart';

/// Memory Game Controller
/// Manages game state, logic, and bot AI
/// This controller handles:
/// - Card flipping and matching
/// - Player turn management
/// - Score tracking
/// - Bot AI for different difficulty levels
/// - Game completion
class MemoryController extends ChangeNotifier {
  late List<MemoryCard> cards;
  late MemoryPlayer player1;
  late MemoryPlayer player2;
  late bool isPlayer1Turn;
  bool gameOver = false;
  String? winner;
  int? firstFlippedIndex;
  int? secondFlippedIndex;
  int matchedPairs = 0;
  bool canFlip = true;

  final delay = GameDelay();
  int _round = 0;
  bool get humanTurn => isPlayer1Turn || !player2.isBot;

  @override
  void dispose() {
    _round++;
    delay.cancel();
    super.dispose();
  }

  // Bot AI memory
  final Map<int, String> botMemory = {};

  /// Initialize game with players
  void initGame({
    required String player1Name,
    required String player2Name,
    required bool isPlayer2Bot,
    required int botDifficulty,
  }) {
    _round++;
    delay.cancel();
    // Reset game state
    cards = _generateCards();
    player1 = MemoryPlayer(name: player1Name);
    player2 = MemoryPlayer(
      name: player2Name,
      isBot: isPlayer2Bot,
      botLevel: botDifficulty,
    );
    isPlayer1Turn = true;
    gameOver = false;
    winner = null;
    firstFlippedIndex = null;
    secondFlippedIndex = null;
    matchedPairs = 0;
    canFlip = true;
    botMemory.clear();

    notifyListeners();
  }

  /// Generate shuffled cards for the game
  List<MemoryCard> _generateCards() {
    final List<MemoryCard> gameCards = [];
    final emojis = AppConstants.memoryEmojis;

    // Create pairs of cards
    int cardId = 0;
    for (int i = 0; i < emojis.length; i++) {
      gameCards.add(MemoryCard(id: cardId++, emoji: emojis[i]));
      gameCards.add(MemoryCard(id: cardId++, emoji: emojis[i]));
    }

    // Shuffle the cards multiple times for better randomization
    final random = Random();
    for (int i = 0; i < 3; i++) {
      gameCards.shuffle(random);
    }
    return gameCards;
  }

  /// Flip a card at the given index
  Future<void> flipCard(int index) async {
    if (!humanTurn) return;
    await _flip(index);
  }

  Future<void> _flip(int index) async {
    // Prevent flipping if game is over or can't flip
    if (gameOver || !canFlip || cards[index].isMatched) {
      return;
    }

    // Prevent flipping if already flipped
    if (firstFlippedIndex == index || secondFlippedIndex == index) {
      return;
    }

    cards[index].toggleFlip();
    notifyListeners();

    // Handle first and second card flips
    if (firstFlippedIndex == null) {
      firstFlippedIndex = index;
    } else if (secondFlippedIndex == null) {
      secondFlippedIndex = index;

      // Check if cards match
      canFlip = false;
      await _checkForMatch(_round);
    }
  }

  /// Check if the two flipped cards match
  Future<void> _checkForMatch(int round) async {
    if (firstFlippedIndex == null || secondFlippedIndex == null) {
      return;
    }

    final firstCard = cards[firstFlippedIndex!];
    final secondCard = cards[secondFlippedIndex!];

    // Record bot memory (for medium and hard difficulty)
    if (player2.isBot) {
      botMemory[firstFlippedIndex!] = firstCard.emoji;
      botMemory[secondFlippedIndex!] = secondCard.emoji;
    }

    // Wait for animation
    if (!await delay.wait(AppConstants.cardFlipDuration) || round != _round) {
      return;
    }

    bool isMatch = firstCard.emoji == secondCard.emoji;

    if (isMatch) {
      // Cards match - add points and continue turn
      firstCard.markAsMatched();
      secondCard.markAsMatched();
      matchedPairs++;

      if (isPlayer1Turn) {
        player1.addPoint();
      } else {
        player2.addPoint();
      }

      // Check if game is over
      if (matchedPairs == AppConstants.memoryPairs) {
        _endGame();
      }
    } else {
      // Cards don't match - flip back and switch turn
      if (!await delay.wait(AppConstants.cardHideDuration) || round != _round) {
        return;
      }
      firstCard.toggleFlip();
      secondCard.toggleFlip();
      isPlayer1Turn = !isPlayer1Turn;
    }

    // Reset flipped card indices
    firstFlippedIndex = null;
    secondFlippedIndex = null;
    canFlip = true;

    notifyListeners();

    // If it's bot's turn and game is not over, make bot move
    if (player2.isBot && !isPlayer1Turn && !gameOver) {
      if (!await delay.wait(const Duration(milliseconds: 500)) ||
          round != _round) {
        return;
      }
      await _makeBotMove(round);
    }
  }

  /// Make a move for the bot player
  /// Difficulty levels:
  /// Easy - random moves
  /// Medium - remembers some cards
  /// Hard - strong memory, smart strategy
  Future<void> _makeBotMove(int round) async {
    if (gameOver || canFlip == false) {
      return;
    }

    int firstIndex = -1;
    int secondIndex = -1;

    final memoryEntries = botMemory.entries
        .where(
          (entry) => !cards[entry.key].isMatched && !cards[entry.key].isFlipped,
        )
        .toList();
    switch (player2.botLevel) {
      case 0: // Easy - random moves
        firstIndex = _getRandomUnmatchedCard();
        if (firstIndex == -1) return; // No unmatched cards left
        secondIndex = _getRandomUnmatchedCard(exclude: firstIndex);
        if (secondIndex == -1) return; // Shouldn't happen but be safe
        break;

      case 1: // Medium - some memory
        // 60% chance to use memory if available
        if (memoryEntries.length >= 2 && Random().nextInt(100) < 60) {
          firstIndex = memoryEntries[0].key;
          // Try to find matching card in memory
          for (var entry in memoryEntries) {
            if (entry.key != firstIndex &&
                entry.value == botMemory[firstIndex] &&
                !cards[entry.key].isMatched) {
              secondIndex = entry.key;
              break;
            }
          }
        }
        // Fallback to random if memory didn't work
        if (secondIndex == -1) {
          if (firstIndex == -1) {
            firstIndex = _getRandomUnmatchedCard();
            if (firstIndex == -1) return;
          }
          secondIndex = _getRandomUnmatchedCard(exclude: firstIndex);
          if (secondIndex == -1) return;
        }
        break;

      case 2: // Hard - strong memory with strategic fallback
        // Use memory if available (80% of the time)
        if (memoryEntries.length >= 2) {
          // Sort to prioritize finding matches
          for (var entry in memoryEntries) {
            if (!cards[entry.key].isMatched) {
              firstIndex = entry.key;
              // Find matching card immediately
              for (var match in memoryEntries) {
                if (match.key != firstIndex &&
                    match.value == botMemory[firstIndex] &&
                    !cards[match.key].isMatched) {
                  secondIndex = match.key;
                  break;
                }
              }
              // If found a match, use it
              if (secondIndex != -1) break;
            }
          }
        }
        // Fallback to smart random moves
        if (secondIndex == -1) {
          if (firstIndex == -1) {
            firstIndex = _getRandomUnmatchedCard();
            if (firstIndex == -1) return;
          }
          secondIndex = _getRandomUnmatchedCard(exclude: firstIndex);
          if (secondIndex == -1) return;
        }
        break;
    }

    // Make sure we have valid indices and they're different
    if (firstIndex == -1 || secondIndex == -1 || firstIndex == secondIndex) {
      return;
    }

    // Flip cards with delay for natural feel
    if (!await delay.wait(const Duration(milliseconds: 300)) || round != _round) {
      return;
    }
    await _flip(firstIndex);
    if (round != _round ||
        !await delay.wait(const Duration(milliseconds: 500)) ||
        round != _round) {
      return;
    }
    await _flip(secondIndex);
  }

  /// Get a random unmatched card index
  int _getRandomUnmatchedCard({int exclude = -1}) {
    final unmatchedIndices = cards
        .asMap()
        .entries
        .where(
          (entry) =>
              !entry.value.isMatched &&
              !entry.value.isFlipped &&
              entry.key != exclude,
        )
        .map((entry) => entry.key)
        .toList();

    if (unmatchedIndices.isEmpty) return -1; // Return -1 if no valid cards
    unmatchedIndices.shuffle();
    return unmatchedIndices.first;
  }

  /// End the game and determine winner
  void _endGame() {
    gameOver = true;

    if (player1.score > player2.score) {
      winner = player1.name;
    } else if (player2.score > player1.score) {
      winner = player2.name;
    } else {
      winner = 'Tie';
    }

    notifyListeners();
  }

  /// Restart the game
  void restartGame() {
    initGame(
      player1Name: player1.name,
      player2Name: player2.name,
      isPlayer2Bot: player2.isBot,
      botDifficulty: player2.botLevel,
    );
  }

  /// Get current player
  MemoryPlayer getCurrentPlayer() {
    return isPlayer1Turn ? player1 : player2;
  }

  /// Get turn indicator text
  String getTurnIndicator() {
    if (gameOver) {
      return 'Game Over!';
    }
    final currentPlayer = getCurrentPlayer();
    return "${currentPlayer.name}'s Turn";
  }
}
