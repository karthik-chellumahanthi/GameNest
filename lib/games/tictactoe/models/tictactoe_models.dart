/// TicTacToe Models
/// Represents all data models for the TicTacToe game
library;

/// Enum for cell states
enum CellState { empty, x, o }

/// Enum for game status
enum GameStatus { playing, xWins, oWins, draw }

/// Enum for bot difficulty
enum BotDifficulty { easy, medium, hard }

/// Model representing a single cell on the board
class TicTacToeCell {
  final int id;
  CellState state;

  TicTacToeCell({required this.id, this.state = CellState.empty});

  /// Reset cell to empty
  void reset() {
    state = CellState.empty;
  }

  /// Set cell value
  void setValue(CellState newState) {
    if (state == CellState.empty) {
      state = newState;
    }
  }
}

/// Model representing the game board
class TicTacToeBoard {
  final List<TicTacToeCell> cells;

  TicTacToeBoard({List<TicTacToeCell>? cells})
    : cells = cells ?? List.generate(9, (i) => TicTacToeCell(id: i));

  /// Get cell at position
  TicTacToeCell getCell(int position) => cells[position];

  /// Get all empty cells
  List<int> getEmptyCells() {
    return cells
        .asMap()
        .entries
        .where((entry) => entry.value.state == CellState.empty)
        .map((entry) => entry.key)
        .toList();
  }

  /// Reset board
  void reset() {
    for (var cell in cells) {
      cell.reset();
    }
  }

  /// Check if board is full
  bool isFull() => getEmptyCells().isEmpty;

  /// Get winner (null if no winner)
  CellState? getWinner() {
    // Winning combinations
    const winningCombinations = [
      [0, 1, 2],
      [3, 4, 5],
      [6, 7, 8],
      [0, 3, 6],
      [1, 4, 7],
      [2, 5, 8],
      [0, 4, 8],
      [2, 4, 6],
    ];

    for (var combo in winningCombinations) {
      final cell0 = cells[combo[0]];
      final cell1 = cells[combo[1]];
      final cell2 = cells[combo[2]];

      if (cell0.state != CellState.empty &&
          cell0.state == cell1.state &&
          cell1.state == cell2.state) {
        return cell0.state;
      }
    }
    return null;
  }
}

/// Model representing a player
class TicTacToePlayer {
  final String name;
  final CellState symbol;
  int wins = 0;

  TicTacToePlayer({required this.name, required this.symbol});

  /// Increment wins
  void addWin() {
    wins++;
  }

  /// Reset wins
  void resetWins() {
    wins = 0;
  }
}

/// Model representing game statistics
class GameStats {
  int xWins = 0;
  int oWins = 0;
  int draws = 0;
  int totalGames = 0;

  /// Add game result
  void addResult(GameStatus status) {
    totalGames++;
    switch (status) {
      case GameStatus.xWins:
        xWins++;
        break;
      case GameStatus.oWins:
        oWins++;
        break;
      case GameStatus.draw:
        draws++;
        break;
      default:
        break;
    }
  }

  /// Reset stats
  void reset() {
    xWins = 0;
    oWins = 0;
    draws = 0;
    totalGames = 0;
  }
}
