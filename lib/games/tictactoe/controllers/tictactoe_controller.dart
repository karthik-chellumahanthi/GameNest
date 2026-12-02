import 'package:flutter/foundation.dart';
import '../models/tictactoe_models.dart';
import '../ai/tictactoe_bot.dart';

/// TicTacToe Game Controller
/// Handles all game logic and state management
class TicTacToeController extends ChangeNotifier {
  late TicTacToeBoard board;
  late TicTacToePlayer playerX;
  late TicTacToePlayer playerO;
  late GameStats stats;
  late GameStatus gameStatus;
  late CellState currentTurn;
  late bool isPlayingWithBot;
  late BotDifficulty botDifficulty;
  late TicTacToeBot? bot;

  bool gameStarted = false;

  /// Initialize game
  void initGame({
    required bool withBot,
    required BotDifficulty botDiff,
    String playerXName = 'X',
    String playerOName = 'O',
  }) {
    board = TicTacToeBoard();
    playerX = TicTacToePlayer(name: playerXName, symbol: CellState.x);
    playerO = TicTacToePlayer(name: playerOName, symbol: CellState.o);
    stats = GameStats();

    isPlayingWithBot = withBot;
    botDifficulty = botDiff;
    bot = withBot ? TicTacToeBot(difficulty: botDiff) : null;

    gameStatus = GameStatus.playing;
    currentTurn = CellState.x; // X always starts
    gameStarted = true;

    notifyListeners();
  }

  /// Play a move
  void playMove(int position) {
    if (!gameStarted || gameStatus != GameStatus.playing) return;
    if (board.getCell(position).state != CellState.empty) return;

    // Player move
    board.getCell(position).setValue(currentTurn);
    _checkGameStatus();

    if (gameStatus == GameStatus.playing) {
      // Switch turn
      currentTurn = currentTurn == CellState.x ? CellState.o : CellState.x;

      // Bot move (if playing with bot and it's bot's turn)
      if (isPlayingWithBot && currentTurn == playerO.symbol) {
        Future.delayed(const Duration(milliseconds: 500), _makeBotMove);
      }
    }

    notifyListeners();
  }

  /// Make bot move
  void _makeBotMove() {
    if (!gameStarted || gameStatus != GameStatus.playing || bot == null) return;

    final bestMove = bot!.getBestMove(board, playerO.symbol);
    if (bestMove != -1) {
      board.getCell(bestMove).setValue(playerO.symbol);
      _checkGameStatus();

      if (gameStatus == GameStatus.playing) {
        currentTurn = CellState.x;
      }
    }

    notifyListeners();
  }

  /// Check game status
  void _checkGameStatus() {
    final winner = board.getWinner();

    if (winner == CellState.x) {
      gameStatus = GameStatus.xWins;
      playerX.addWin();
      stats.addResult(GameStatus.xWins);
    } else if (winner == CellState.o) {
      gameStatus = GameStatus.oWins;
      playerO.addWin();
      stats.addResult(GameStatus.oWins);
    } else if (board.isFull()) {
      gameStatus = GameStatus.draw;
      stats.addResult(GameStatus.draw);
    }
  }

  /// Restart game (keep scores)
  void restartGame() {
    board.reset();
    gameStatus = GameStatus.playing;
    currentTurn = CellState.x;
    notifyListeners();
  }

  /// New series (reset scores)
  void newSeries({required bool withBot, required BotDifficulty botDiff}) {
    initGame(
      withBot: withBot,
      botDiff: botDiff,
      playerXName: isPlayingWithBot ? 'You' : playerX.name,
      playerOName: isPlayingWithBot ? 'Bot' : playerO.name,
    );
    stats.reset();
    playerX.resetWins();
    playerO.resetWins();
  }

  /// Get winner name
  String? getWinnerName() {
    switch (gameStatus) {
      case GameStatus.xWins:
        return playerX.name;
      case GameStatus.oWins:
        return playerO.name;
      case GameStatus.draw:
        return 'Draw';
      default:
        return null;
    }
  }

  /// Get current player name
  String getCurrentPlayerName() {
    return currentTurn == CellState.x ? playerX.name : playerO.name;
  }

  /// Get board state for display
  List<CellState> getBoardState() {
    return board.cells.map((cell) => cell.state).toList();
  }

}
