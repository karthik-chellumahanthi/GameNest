// ludo_models.dart
//
// Pure data layer: enums, Player/Coin/Team models, and the board's
// coordinate geometry (LudoPaths). Nothing here depends on Flutter widgets
// (only `dart:ui`-free primitives), which keeps this file reusable for a
// future server-authoritative / online-multiplayer engine.

/// The four canonical Ludo colors. Order matters: it defines turn order
/// (Red -> Green -> Yellow -> Blue) and is used to derive each color's
/// offset on the shared 52-cell track (`colorIndex * 13`).
enum PlayerColorEnum { red, green, yellow, blue }

enum PlayerType { human, bot }

enum GameStatus { setup, rolling, moving, gameOver }

/// A coin's lifecycle:
///  - base: sitting in the home yard, not yet on the board (needs a 6)
///  - onPath: traveling the shared 52-cell track
///  - homeStretch: on its own private 6-cell colored corridor
///  - finished: reached the center, done
enum CoinState { base, onPath, homeStretch, finished }

extension PlayerColorX on PlayerColorEnum {
  String get label {
    switch (this) {
      case PlayerColorEnum.red:
        return 'Red';
      case PlayerColorEnum.green:
        return 'Green';
      case PlayerColorEnum.yellow:
        return 'Yellow';
      case PlayerColorEnum.blue:
        return 'Blue';
    }
  }

  /// Index 0-3 used for all rotation/offset math.
  int get order => index;
}

/// A single coin (pawn). `pathIndex` is a *local* step counter:
///   -1            -> still in base (home yard)
///   0..50         -> on the shared 52-cell track (51 steps used)
///   51..56        -> on this color's private 6-cell home stretch
///   57            -> finished (reached center)
class LudoCoin {
  LudoCoin({
    required this.id,
    required this.color,
    required this.baseSlot,
  });

  final String id; // e.g. "red_0"
  final PlayerColorEnum color;
  final int baseSlot; // 0-3, which yard slot it sits in while at base

  int pathIndex = -1;

  CoinState get state {
    if (pathIndex == -1) return CoinState.base;
    if (pathIndex == 57) return CoinState.finished;
    if (pathIndex >= 51) return CoinState.homeStretch;
    return CoinState.onPath;
  }

  bool get isAtBase => pathIndex == -1;
  bool get isFinished => pathIndex == 57;

  /// The absolute cell on the shared track (0-51), or null if the coin is
  /// not currently on the shared track (i.e. it's at base, in its private
  /// home stretch, or finished). Two coins are "on the same shared cell"
  /// iff their globalTrackIndex is equal and non-null.
  int? get globalTrackIndex {
    if (pathIndex < 0 || pathIndex > 50) return null;
    return (LudoPaths.startIndex[color]! + pathIndex) % 52;
  }

  LudoCoin copy() => LudoCoin(id: id, color: color, baseSlot: baseSlot)
    ..pathIndex = pathIndex;

  @override
  String toString() => '$id@$pathIndex';
}

class Team {
  Team({required this.id, required this.name, required this.playerIds});
  final String id; // "team_a" | "team_b"
  final String name; // "Team A" | "Team B"
  final List<String> playerIds;
}

class LudoPlayer {
  LudoPlayer({
    required this.id, // "A" | "B" | "C" | "D"
    required this.color,
    required this.type,
    this.teamId,
  }) : coins = List.generate(
          4,
          (i) => LudoCoin(id: '${color.name}_$i', color: color, baseSlot: i),
        );

  final String id;
  final PlayerColorEnum color;
  final PlayerType type;
  String? teamId;

  final List<LudoCoin> coins;

  bool get hasWon => coins.every((c) => c.isFinished);
  int get finishedCount => coins.where((c) => c.isFinished).length;

  String get displayName => 'Player $id';
}

/// Static geometry describing the physical board. All coordinates are grid
/// cells in a 15x15 grid (col, row), 0-indexed, matching a standard Ludo
/// board: a plus-shaped track with four 6x6 colored home yards in the
/// corners and a 3x3 home-triangle region in the very center (col/row 6-8).
class LudoPaths {
  LudoPaths._();

  /// The 52-cell shared track, listed in the fixed direction of travel.
  /// Index 0 is Red's exit square. Every other color's exit square is
  /// simply this list rotated by `13 * colorOrder` (a 90-degree rotation
  /// of the board), which is why `startIndex` below is a clean formula.
  static const List<List<int>> sharedTrack = [
    [1, 6], [2, 6], [3, 6], [4, 6], [5, 6], // 0-4
    [6, 5], [6, 4], [6, 3], [6, 2], [6, 1], [6, 0], // 5-10
    [7, 0], [8, 0], // 11-12
    [8, 1], [8, 2], [8, 3], [8, 4], [8, 5], // 13-17
    [9, 6], [10, 6], [11, 6], [12, 6], [13, 6], [14, 6], // 18-23
    [14, 7], [14, 8], // 24-25
    [13, 8], [12, 8], [11, 8], [10, 8], [9, 8], // 26-30
    [8, 9], [8, 10], [8, 11], [8, 12], [8, 13], [8, 14], // 31-36
    [7, 14], [6, 14], // 37-38
    [6, 13], [6, 12], [6, 11], [6, 10], [6, 9], // 39-43
    [5, 8], [4, 8], [3, 8], [2, 8], [1, 8], [0, 8], // 44-49
    [0, 7], [0, 6], // 50-51
  ];

  /// Each color's entry index into [sharedTrack].
  static final Map<PlayerColorEnum, int> startIndex = {
    PlayerColorEnum.red: 0,
    PlayerColorEnum.green: 13,
    PlayerColorEnum.yellow: 26,
    PlayerColorEnum.blue: 39,
  };

  /// Star safe-cells in addition to the four start squares (classic Ludo:
  /// one extra safe cell 8 steps into every color's run).
  static final Set<int> extraSafeIndices = {8, 21, 34, 47};

  static bool isGlobalIndexSafe(int globalIndex) {
    return extraSafeIndices.contains(globalIndex) ||
        startIndex.values.contains(globalIndex);
  }

  /// Each color's private 6-cell home stretch, ordered from the entrance
  /// (just off the shared track) to the cell just before the center.
  static final Map<PlayerColorEnum, List<List<int>>> homeStretch = {
    PlayerColorEnum.red: [
      [1, 7], [2, 7], [3, 7], [4, 7], [5, 7], [6, 7],
    ],
    PlayerColorEnum.green: [
      [7, 1], [7, 2], [7, 3], [7, 4], [7, 5], [7, 6],
    ],
    PlayerColorEnum.yellow: [
      [13, 7], [12, 7], [11, 7], [10, 7], [9, 7], [8, 7],
    ],
    PlayerColorEnum.blue: [
      [7, 13], [7, 12], [7, 11], [7, 10], [7, 9], [7, 8],
    ],
  };

  static const List<int> center = [7, 7];

  /// Base-yard slot coordinates (2x2 arrangement) inside each colored
  /// corner square, used to place coins that are still at home.
  static final Map<PlayerColorEnum, List<List<int>>> baseSlots = {
    PlayerColorEnum.red: [
      [2, 2], [4, 2], [2, 4], [4, 4],
    ],
    PlayerColorEnum.green: [
      [10, 2], [12, 2], [10, 4], [12, 4],
    ],
    PlayerColorEnum.yellow: [
      [10, 10], [12, 10], [10, 12], [12, 12],
    ],
    PlayerColorEnum.blue: [
      [2, 10], [4, 10], [2, 12], [4, 12],
    ],
  };

  /// Resolves a coin's current grid cell [col, row], regardless of state.
  static List<int> gridPositionOf(LudoCoin coin) {
    switch (coin.state) {
      case CoinState.base:
        return baseSlots[coin.color]![coin.baseSlot];
      case CoinState.onPath:
        final globalIdx = coin.globalTrackIndex!;
        return sharedTrack[globalIdx];
      case CoinState.homeStretch:
        final localHomeIdx = coin.pathIndex - 51; // 0-5
        return homeStretch[coin.color]![localHomeIdx];
      case CoinState.finished:
        return center;
    }
  }

  /// Total steps a coin must take from leaving base to reaching the
  /// center (used for dice-move validation: cannot overshoot).
  static const int totalSteps = 57; // 0..56 movement + landing on 57 = home
}
