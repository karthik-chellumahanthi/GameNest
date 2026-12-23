// ludo_controller.dart
//
// All game rules live here, isolated from UI. `LudoController` is a
// ChangeNotifier so any widget can listen for state changes; it exposes a
// small, deliberate API (rollDice / playCoin / valid-move queries) so a
// future online-multiplayer layer could replace the "who moves next" and
// "apply this action" plumbing with network calls without touching the UI.

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'ludo_models.dart';

/// One resolved capture event, surfaced so the UI can show a toast/animation.
class CaptureEvent {
  CaptureEvent({required this.attacker, required this.victims});
  final LudoPlayer attacker;
  final List<LudoCoin> victims;
}

class LudoController extends ChangeNotifier {
  LudoController({
    required this.players,
    required this.teamMode,
    this.teams = const [],
    Random? random,
  }) : _random = random ?? Random();

  factory LudoController.match(List<PlayerType> types, {required bool teamMode}) {
    if (types.length < 2 || types.length > 4 || (teamMode && types.length != 4)) {
      throw const FormatException('Invalid Ludo player count');
    }
    final players = List.generate(types.length, (i) => LudoPlayer(
      id: 'ABCD'[i],
      color: types.length == 2 && i == 1 ? PlayerColorEnum.yellow : PlayerColorEnum.values[i],
      type: teamMode ? PlayerType.human : types[i],
      teamId: teamMode ? (i.isEven ? 'team_a' : 'team_b') : null,
    ));
    return LudoController(players: players, teamMode: teamMode, teams: [
      if (teamMode) ...[
        Team(id: 'team_a', name: 'Team A', playerIds: const ['A', 'C']),
        Team(id: 'team_b', name: 'Team B', playerIds: const ['B', 'D']),
      ],
    ]);
  }

  Map<String, dynamic> snapshot() => {
    'team': teamMode,
    'types': [for (final p in players) p.type.name],
    'positions': [for (final p in players) for (final c in p.coins) c.pathIndex],
    'turn': currentPlayerIndex, 'die': diceValue, 'rolled': diceRolledThisTurn,
    'sixes': consecutiveSixes, 'extra': extraTurnPending,
    'humanRolls': _humanRolls, 'nextOffer': _nextOfferRoll,
  };

  factory LudoController.restore(Map<String, dynamic> data) {
    final match = LudoController.match(
      [for (final t in data['types'] as List) PlayerType.values.byName(t as String)],
      teamMode: data['team'] as bool,
    );
    final positions = List<int>.from(data['positions'] as List);
    if (positions.length != 4 * match.players.length ||
        positions.any((v) => v < -1 || v > 57)) {
      throw const FormatException('Invalid Ludo positions');
    }
    int i = 0;
    for (final player in match.players) {
      for (final coin in player.coins) {
        coin.pathIndex = positions[i++];
      }
    }
    match.currentPlayerIndex = data['turn'] as int;
    match.diceValue = data['die'] as int;
    match.diceRolledThisTurn = data['rolled'] as bool;
    match.consecutiveSixes = data['sixes'] as int;
    match.extraTurnPending = data['extra'] as bool;
    match._humanRolls = data['humanRolls'] as int;
    match._nextOfferRoll = data['nextOffer'] as int;
    match._checkWinConditions();
    if (match.status == GameStatus.gameOver || match.currentPlayer.hasWon ||
        match.diceValue < 1 || match.diceValue > 6 ||
        match.consecutiveSixes < 0 || match.consecutiveSixes > 2 ||
        match._humanRolls < 0 || match._nextOfferRoll < 0) {
      throw const FormatException('Invalid Ludo turn');
    }
    if (match.diceRolledThisTurn) {
      match.status = GameStatus.moving;
      match.validMoveCoinIds = match._computeValidMoves(match.currentPlayer, match.diceValue);
    }
    return match;
  }

  final List<LudoPlayer> players;
  final bool teamMode;
  final List<Team> teams;
  final Random _random;

  GameStatus status = GameStatus.rolling;
  int currentPlayerIndex = 0;
  int diceValue = 1;
  bool diceRolledThisTurn = false;
  int consecutiveSixes = 0;

  /// Coin ids the current player may legally move with the current dice
  /// value. Populated right after a roll; UI highlights these.
  List<String> validMoveCoinIds = [];

  /// Winners (player ids, or team ids in team mode) in finishing order.
  final List<String> winnersOrder = [];

  CaptureEvent? lastCapture;
  bool extraTurnPending = false;
  Timer? _noMoveTimer;
  int _humanRolls = 0, _nextOfferRoll = 0;

  int get releaseOfferCount {
    if (status != GameStatus.rolling || diceRolledThisTurn || isCurrentPlayerBot ||
        _humanRolls < _nextOfferRoll ||
        players.where((p) => p.type == PlayerType.human).length != 1) {
      return 0;
    }
    if (currentPlayer.coins.any((c) => !c.isAtBase && !c.isFinished)) return 0;
    return min(2, currentPlayer.coins.where((c) => c.isAtBase).length);
  }

  void answerReleaseOffer(bool accepted) {
    final count = releaseOfferCount;
    if (count == 0) return;
    if (accepted) {
      for (final coin in currentPlayer.coins.where((c) => c.isAtBase).take(count)) {
        coin.pathIndex = 0;
      }
    } else {
      _nextOfferRoll = _humanRolls + 6;
    }
    notifyListeners();
  }

  LudoPlayer get currentPlayer => players[currentPlayerIndex];

  bool get isCurrentPlayerBot => currentPlayer.type == PlayerType.bot;

  String? teamIdOf(LudoPlayer p) => teamMode ? p.teamId : null;

  Team? _teamById(String id) {
    for (final t in teams) {
      if (t.id == id) return t;
    }
    return null;
  }

  // ---------------------------------------------------------------------
  // Dice
  // ---------------------------------------------------------------------

  /// Rolls the dice for the current player. Returns the rolled value.
  ///
  /// When [autoAdvanceOnNoMove] is true (default), a short timer advances the
  /// turn automatically if there are no legal moves. UI layers that play a
  /// longer dice-spin animation can pass `false` and call [passTurnAfterNoMove]
  /// once the animation finishes.
  int rollDice({bool autoAdvanceOnNoMove = true}) {
    if (diceRolledThisTurn || status == GameStatus.gameOver) return diceValue;
    _noMoveTimer?.cancel();
    if (!isCurrentPlayerBot) _humanRolls++;
    diceValue = 1 + _random.nextInt(6);
    diceRolledThisTurn = true;
    status = GameStatus.moving;
    validMoveCoinIds = _computeValidMoves(currentPlayer, diceValue);

    if (validMoveCoinIds.isEmpty && autoAdvanceOnNoMove) {
      // No legal move: forfeit turn after a brief beat.
      _noMoveTimer = Timer(
        const Duration(milliseconds: 550),
        passTurnAfterNoMove,
      );
    }
    notifyListeners();
    return diceValue;
  }

  /// Passes the turn to the next active player when the current player has
  /// rolled and has no legal moves.
  void passTurnAfterNoMove() {
    _noMoveTimer?.cancel();
    if (!diceRolledThisTurn || validMoveCoinIds.isNotEmpty) return;
    if (status == GameStatus.gameOver) return;
    _advanceTurn(grantExtraRoll: false);
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Valid move computation
  // ---------------------------------------------------------------------

  List<String> _computeValidMoves(LudoPlayer player, int dice) {
    final moves = <String>[];
    for (final coin in player.coins) {
      if (coin.isFinished) continue;
      if (coin.isAtBase) {
        if (dice == 6) moves.add(coin.id);
        continue;
      }
      final target = coin.pathIndex + dice;
      if (target <= LudoPaths.totalSteps - 1) {
        // totalSteps-1 == 56 is the last valid index (57 would overshoot
        // by convention here; landing exactly on 56 -> next section marks
        // it finished). We treat pathIndex 56 as the final home stretch
        // cell and require an exact roll to step onto "finished" (57).
        moves.add(coin.id);
      } else if (target == LudoPaths.totalSteps) {
        moves.add(coin.id); // exact roll to finish
      }
      // else: overshoot, illegal move for this coin.
    }
    return moves;
  }

  // ---------------------------------------------------------------------
  // Playing a move
  // ---------------------------------------------------------------------

  /// Executes moving `coinId` by the current dice value. Handles bring-out,
  /// captures, team-stack rules, extra turns, and win checks.
  void playCoin(String coinId) {
    if (!validMoveCoinIds.contains(coinId)) return;
    final player = currentPlayer;
    final coin = player.coins.firstWhere((c) => c.id == coinId);

    bool reachedHomeThisMove = false;

    if (coin.isAtBase) {
      coin.pathIndex = 0; // steps onto its own start square
    } else {
      coin.pathIndex += diceValue;
      if (coin.pathIndex == LudoPaths.totalSteps) {
        coin.pathIndex = 57; // finished sentinel used by CoinState.finished
        reachedHomeThisMove = true;
      }
    }

    lastCapture = null;
    if (!reachedHomeThisMove) {
      lastCapture = _resolveCaptures(player, coin);
    }

    final rolledSix = diceValue == 6;
    final bonusTurn = rolledSix || reachedHomeThisMove;

    _checkWinConditions();

    if (status != GameStatus.gameOver) {
      if (rolledSix) {
        consecutiveSixes++;
      } else {
        consecutiveSixes = 0;
      }
      // Three consecutive sixes forfeits the extra turn (standard rule),
      // otherwise a 6 OR reaching home grants another roll.
      final grantExtra = bonusTurn && consecutiveSixes < 3;
      _advanceTurn(grantExtraRoll: grantExtra);
    }

    notifyListeners();
  }

  /// Applies capture / team-stacking rules after `coin` lands on its new
  /// cell. Only relevant while the coin is on the shared track (private
  /// home stretches and the center are never contested).
  CaptureEvent? _resolveCaptures(LudoPlayer mover, LudoCoin coin) {
    final globalIdx = coin.globalTrackIndex;
    if (globalIdx == null) return null; // in home stretch, not shared
    if (LudoPaths.isGlobalIndexSafe(globalIdx)) return null; // safe cell

    // All coins (across all players) currently sitting on this cell,
    // excluding the mover itself.
    final occupants = <LudoCoin>[];
    for (final p in players) {
      if (p == mover) {
        for (final c in p.coins) {
          if (c != coin && c.globalTrackIndex == globalIdx) {
            occupants.add(c); // teammate/own coin already there -> stack
          }
        }
        continue;
      }
      for (final c in p.coins) {
        if (c.globalTrackIndex == globalIdx) occupants.add(c);
      }
    }
    if (occupants.isEmpty) return null;

    final moverTeam = teamIdOf(mover);

    // Partition occupants by "side" (team id in team mode, else player id).
    final Map<String, List<LudoCoin>> bySide = {};
    for (final c in occupants) {
      final owner = players.firstWhere((p) => p.coins.contains(c));
      final side = teamMode ? (owner.teamId ?? owner.id) : owner.id;
      bySide.putIfAbsent(side, () => []).add(c);
    }

    final moverSide = teamMode ? (moverTeam ?? mover.id) : mover.id;
    // Coins already stacked with the mover from the same side: friendly,
    // never eliminated, and confirm the mover now forms a stack.
    final ownSideCount =
        (bySide[moverSide]?.length ?? 0) + 1; // +1 for the moving coin

    final victims = <LudoCoin>[];
    for (final entry in bySide.entries) {
      if (entry.key == moverSide) continue; // friendly stack, skip
      final opponentCoins = entry.value;
      if (opponentCoins.length >= 2) {
        // Opponent has a safe stack of 2+. Only a same-side stack of 2+
        // arriving together can break it.
        if (ownSideCount >= 2) {
          victims.addAll(opponentCoins);
        }
      } else {
        // Single opponent coin on an unsafe cell: always captured.
        victims.addAll(opponentCoins);
      }
    }

    if (victims.isEmpty) return null;
    for (final v in victims) {
      v.pathIndex = -1; // sent back to base
    }
    return CaptureEvent(attacker: mover, victims: victims);
  }

  // ---------------------------------------------------------------------
  // Turn advancement
  // ---------------------------------------------------------------------

  void _advanceTurn({required bool grantExtraRoll}) {
    diceRolledThisTurn = false;
    validMoveCoinIds = [];
    extraTurnPending = grantExtraRoll;

    if (!grantExtraRoll) {
      consecutiveSixes = 0;
      currentPlayerIndex = _nextActivePlayerIndex(currentPlayerIndex);
    }
    status = GameStatus.rolling;
  }

  int _nextActivePlayerIndex(int from) {
    var idx = from;
    for (var i = 0; i < players.length; i++) {
      idx = (idx + 1) % players.length;
      final p = players[idx];
      if (teamMode) {
        final team = _teamById(p.teamId ?? '');
        final teamDone = team != null &&
            team.playerIds
                .map((id) => players.firstWhere((pl) => pl.id == id))
                .every((pl) => pl.hasWon);
        if (!p.hasWon && !teamDone) return idx;
      } else {
        if (!p.hasWon) return idx;
      }
    }
    return from;
  }

  void _checkWinConditions() {
    // The game ends as soon as the first player (or, in team mode, the
    // first team) completes all of their coins — that side is the winner.
    if (teamMode) {
      for (final team in teams) {
        if (winnersOrder.contains(team.id)) continue;
        final teamPlayers =
            team.playerIds.map((id) => players.firstWhere((p) => p.id == id));
        if (teamPlayers.every((p) => p.hasWon)) {
          winnersOrder.add(team.id);
        }
      }
    } else {
      for (final p in players) {
        if (p.hasWon && !winnersOrder.contains(p.id)) {
          winnersOrder.add(p.id);
        }
      }
    }
    if (winnersOrder.isNotEmpty) {
      status = GameStatus.gameOver;
    }
  }

  // ---------------------------------------------------------------------
  // Hard-mode Bot AI
  // ---------------------------------------------------------------------
  //
  // Scoring heuristic per candidate move (higher = better):
  //   +100   captures an opponent coin
  //   +40    forms/extends a safe same-team stack
  //   +25    lands on a star/start safe cell
  //   -60    lands somewhere an opponent could capture it next turn
  //   +1..6  general progress (closer to home is better), scaled small
  //          so it only acts as a tie-breaker against the rules above.
  //   +200   brings the coin all the way home (finishes it)
  //   +15    brings a coin out of base when a 6 is rolled and no capture
  //          is otherwise available (board presence has value)

  /// Picks the best coin for the bot to play; call after rollDice() when
  /// `isCurrentPlayerBot` is true and `validMoveCoinIds` is non-empty.
  String chooseBotMove() {
    final player = currentPlayer;
    String bestId = validMoveCoinIds.first;
    double bestScore = double.negativeInfinity;

    for (final coinId in validMoveCoinIds) {
      final coin = player.coins.firstWhere((c) => c.id == coinId);
      final score = _scoreMove(player, coin);
      if (score > bestScore) {
        bestScore = score;
        bestId = coinId;
      }
    }
    return bestId;
  }

  double _scoreMove(LudoPlayer player, LudoCoin coin) {
    // Simulate the move on a scratch copy of the full board so scoring
    // never mutates real game state.
    final simPlayers = players.map((p) {
      final clone = LudoPlayer(id: p.id, color: p.color, type: p.type)
        ..teamId = p.teamId;
      for (var i = 0; i < p.coins.length; i++) {
        clone.coins[i].pathIndex = p.coins[i].pathIndex;
      }
      return clone;
    }).toList();

    final simPlayer = simPlayers.firstWhere((p) => p.id == player.id);
    final simCoin = simPlayer.coins.firstWhere((c) => c.id == coin.id);

    double score = 0;

    final wasAtBase = simCoin.isAtBase;
    if (wasAtBase) {
      simCoin.pathIndex = 0;
      score += 15;
    } else {
      simCoin.pathIndex += diceValue;
      if (simCoin.pathIndex >= LudoPaths.totalSteps) {
        simCoin.pathIndex = 57;
        score += 200; // finishing is (almost) always best
        return score;
      }
    }

    // Capture / stack evaluation using the same logic as the real resolver,
    // run against the simulated board.
    final tempController = LudoController(
      players: simPlayers,
      teamMode: teamMode,
      teams: teams,
      random: _random,
    );
    final capture = tempController._resolveCaptures(simPlayer, simCoin);
    if (capture != null) {
      score += 100 * capture.victims.length;
    }

    final globalIdx = simCoin.globalTrackIndex;
    if (globalIdx != null) {
      if (LudoPaths.isGlobalIndexSafe(globalIdx)) {
        score += 25;
      } else {
        // Same-team stack bonus.
        final side = teamMode ? (simPlayer.teamId ?? simPlayer.id) : simPlayer.id;
        final teammatesHere = simPlayers
            .where((p) => (teamMode ? (p.teamId ?? p.id) : p.id) == side)
            .expand((p) => p.coins)
            .where((c) => c != simCoin && c.globalTrackIndex == globalIdx)
            .length;
        if (teammatesHere > 0) score += 40;

        // Danger check: could any opponent coin reach this cell in one
        // roll (1-6), landing an eliminating hit?
        if (_isCellDangerous(simPlayers, simPlayer, globalIdx)) {
          score -= 60;
        }
      }
    }

    // Small tie-breaking bonus for raw progress toward home.
    score += simCoin.pathIndex * 0.05;

    return score;
  }

  /// True if any opponent coin (not on this cell already, not same side)
  /// could land exactly on `globalIdx` with a single die roll of 1-6,
  /// and such a landing would actually capture (i.e. the cell isn't safe
  /// and the defending stack isn't already a protected pair of 2+).
  bool _isCellDangerous(
    List<LudoPlayer> simPlayers,
    LudoPlayer mover,
    int globalIdx,
  ) {
    if (LudoPaths.isGlobalIndexSafe(globalIdx)) return false;
    final moverSide = teamMode ? (mover.teamId ?? mover.id) : mover.id;

    for (final p in simPlayers) {
      final side = teamMode ? (p.teamId ?? p.id) : p.id;
      if (side == moverSide) continue;
      for (final c in p.coins) {
        if (c.isAtBase || c.isFinished || c.state == CoinState.homeStretch) {
          continue;
        }
        for (var d = 1; d <= 6; d++) {
          final target = c.pathIndex + d;
          if (target > LudoPaths.totalSteps) continue;
          final targetGlobal = (target <= 50)
              ? (LudoPaths.startIndex[c.color]! + target) % 52
              : null;
          if (targetGlobal == globalIdx) return true;
        }
      }
    }
    return false;
  }

  // ---------------------------------------------------------------------
  // Reset
  // ---------------------------------------------------------------------

  void restart() {
    _humanRolls = _nextOfferRoll = 0;
    _noMoveTimer?.cancel();
    for (final p in players) {
      for (final c in p.coins) {
        c.pathIndex = -1;
      }
    }
    currentPlayerIndex = 0;
    diceValue = 1;
    diceRolledThisTurn = false;
    consecutiveSixes = 0;
    validMoveCoinIds = [];
    winnersOrder.clear();
    lastCapture = null;
    extraTurnPending = false;
    status = GameStatus.rolling;
    notifyListeners();
  }

  @override
  void dispose() {
    _noMoveTimer?.cancel();
    super.dispose();
  }
}
