import 'dart:math';
import '../models/tictactoe_models.dart';

/// TicTacToe AI Bot for different difficulty levels
class TicTacToeBot {
  final BotDifficulty difficulty;
  final Random _random = Random();

  TicTacToeBot({required this.difficulty});

  /// Get the best move for the bot
  /// Returns the cell position (0-8) where the bot should place its symbol
  int getBestMove(TicTacToeBoard board, CellState botSymbol) {
    switch (difficulty) {
      case BotDifficulty.easy:
        return _getEasyMove(board);
      case BotDifficulty.medium:
        return _getMediumMove(board, botSymbol);
      case BotDifficulty.hard:
        return _getHardMove(board, botSymbol);
    }
  }

  /// Easy mode: Random move from available cells
  int _getEasyMove(TicTacToeBoard board) {
    final emptyCells = board.getEmptyCells();
    if (emptyCells.isEmpty) return -1;
    return emptyCells[_random.nextInt(emptyCells.length)];
  }

  /// Medium mode: 70% chance to play smart, 30% chance to play random
  int _getMediumMove(TicTacToeBoard board, CellState botSymbol) {
    if (_random.nextDouble() < 0.7) {
      return _getSmartMove(board, botSymbol);
    } else {
      return _getEasyMove(board);
    }
  }

  /// Hard mode: Use minimax algorithm for optimal play
  int _getHardMove(TicTacToeBoard board, CellState botSymbol) {
    final playerSymbol = botSymbol == CellState.x ? CellState.o : CellState.x;
    int bestScore = -9999;
    int bestMove = -1;

    for (int i = 0; i < 9; i++) {
      if (board.getCell(i).state == CellState.empty) {
        board.getCell(i).setValue(botSymbol);
        int score = _minimax(board, 0, false, botSymbol, playerSymbol);
        board.getCell(i).reset();

        if (score > bestScore) {
          bestScore = score;
          bestMove = i;
        }
      }
    }

    return bestMove;
  }

  /// Smart move: Prioritize winning/blocking/center
  int _getSmartMove(TicTacToeBoard board, CellState botSymbol) {
    final playerSymbol = botSymbol == CellState.x ? CellState.o : CellState.x;

    // 1. Try to win
    final winningMove = _findWinningMove(board, botSymbol);
    if (winningMove != -1) return winningMove;

    // 2. Block opponent's winning move
    final blockingMove = _findWinningMove(board, playerSymbol);
    if (blockingMove != -1) return blockingMove;

    // 3. Take center if available
    if (board.getCell(4).state == CellState.empty) return 4;

    // 4. Take corner if available
    final corners = [0, 2, 6, 8];
    final availableCorners = corners
        .where((pos) => board.getCell(pos).state == CellState.empty)
        .toList();
    if (availableCorners.isNotEmpty) {
      return availableCorners[_random.nextInt(availableCorners.length)];
    }

    // 5. Take any available cell
    final emptyCells = board.getEmptyCells();
    if (emptyCells.isNotEmpty) {
      return emptyCells[_random.nextInt(emptyCells.length)];
    }

    return -1;
  }

  /// Find a move that would result in a win for the given symbol
  int _findWinningMove(TicTacToeBoard board, CellState symbol) {
    for (int i = 0; i < 9; i++) {
      if (board.getCell(i).state == CellState.empty) {
        board.getCell(i).setValue(symbol);
        if (board.getWinner() == symbol) {
          board.getCell(i).reset();
          return i;
        }
        board.getCell(i).reset();
      }
    }
    return -1;
  }

  /// Minimax algorithm for optimal play (hard difficulty)
  int _minimax(
    TicTacToeBoard board,
    int depth,
    bool isMaximizing,
    CellState botSymbol,
    CellState playerSymbol,
  ) {
    final winner = board.getWinner();

    // Terminal states
    if (winner == botSymbol) return 10 - depth; // Bot wins
    if (winner == playerSymbol) return depth - 10; // Player wins
    if (board.isFull()) return 0; // Draw

    if (isMaximizing) {
      int bestScore = -9999;
      for (int i = 0; i < 9; i++) {
        if (board.getCell(i).state == CellState.empty) {
          board.getCell(i).setValue(botSymbol);
          int score = _minimax(
            board,
            depth + 1,
            false,
            botSymbol,
            playerSymbol,
          );
          board.getCell(i).reset();
          bestScore = max(bestScore, score);
        }
      }
      return bestScore;
    } else {
      int bestScore = 9999;
      for (int i = 0; i < 9; i++) {
        if (board.getCell(i).state == CellState.empty) {
          board.getCell(i).setValue(playerSymbol);
          int score = _minimax(board, depth + 1, true, botSymbol, playerSymbol);
          board.getCell(i).reset();
          bestScore = min(bestScore, score);
        }
      }
      return bestScore;
    }
  }
}
