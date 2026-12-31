import 'reward_test_setup.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/ludo/dice_widget.dart';
import 'package:game_nest/games/ludo/ludo_controller.dart';
import 'package:game_nest/games/ludo/ludo_game_screen.dart';
import 'package:game_nest/games/ludo/ludo_models.dart';
import 'package:game_nest/games/ludo/player_setup_screen.dart';

/// Deterministic Random stub returning values from a fixed sequence (0-based for nextInt).
class _StubRandom implements Random {
  _StubRandom(this.values);
  final List<int> values;
  int _idx = 0;

  @override
  int nextInt(int max) {
    final v = values[_idx % values.length];
    _idx++;
    return v % max;
  }

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0.0;
}

Future<void> _pumpFor(
  WidgetTester tester,
  Duration total, {
  Duration step = const Duration(milliseconds: 50),
}) async {
  var elapsed = Duration.zero;
  while (elapsed < total) {
    await tester.pump(step);
    elapsed += step;
  }
}

List<LudoPlayer> _twoHumanPlayers() => [
      LudoPlayer(
        id: 'A',
        color: PlayerColorEnum.red,
        type: PlayerType.human,
      ),
      LudoPlayer(
        id: 'B',
        color: PlayerColorEnum.yellow,
        type: PlayerType.human,
      ),
    ];

void main() {
  configureRewardTests();
  group('LudoController rules', () {
    test('the triangle grants a bonus roll and a larger roll overshoots', () {
      final game = LudoController.match([
        PlayerType.bot,
        PlayerType.human,
      ], teamMode: false);
      addTearDown(game.dispose);
      final turn = {
        ...game.snapshot(),
        'positions': [10, 55, 56, -1, -1, -1, -1, -1],
        'rolled': true,
      };
      final exact = LudoController.restore({...turn, 'die': 1});
      addTearDown(exact.dispose);
      expect(exact.chooseBotMove(), 'red_1');
      exact.playCoin('red_1');
      expect(exact.currentPlayerIndex, 0);
      expect(exact.extraTurnPending, isTrue);
      expect(exact.currentPlayer.finishedCount, 2);
      expect(exact.currentPlayer.coins[1].pathIndex, 56);

      final overshoot = LudoController.restore({...turn, 'die': 2});
      addTearDown(overshoot.dispose);
      expect(overshoot.validMoveCoinIds, ['red_0']);
      overshoot.playCoin('red_1');
      expect(overshoot.currentPlayer.coins[1].pathIndex, 55);
    });

    test('old saves keep finished coins and count coins on the triangle', () {
      final game = LudoController.match(
        [PlayerType.human, PlayerType.human],
        teamMode: false,
      );
      addTearDown(game.dispose);
      final old = game.snapshot()..remove('finishStep');
      final resumed = LudoController.restore({
        ...old,
        'positions': [57, 56, 55, -1, -1, -1, -1, -1],
        'rolled': true,
        'die': 1,
      });
      addTearDown(resumed.dispose);
      expect(resumed.currentPlayer.finishedCount, 2);
      expect(resumed.validMoveCoinIds, ['red_2']);
      expect(resumed.snapshot()['positions'], [56, 56, 55, -1, -1, -1, -1, -1]);

      final won = LudoController.restore({
        ...old,
        'positions': [57, 57, 57, 56, -1, -1, -1, -1],
        'rolled': true,
      });
      addTearDown(won.dispose);
      expect(won.status, GameStatus.gameOver);
      expect(won.winnersOrder, ['A']);
      expect(won.diceRolledThisTurn, isFalse);
    });

    test('a teammate already home in an old save passes to the next player', () {
      final game = LudoController.match(
        List.filled(4, PlayerType.human),
        teamMode: true,
      );
      addTearDown(game.dispose);
      final old = game.snapshot()..remove('finishStep');
      final resumed = LudoController.restore({
        ...old,
        'positions': [57, 57, 57, 56, ...List.filled(12, -1)],
        'rolled': true,
      });
      addTearDown(resumed.dispose);
      expect(resumed.players.first.hasWon, isTrue);
      expect(resumed.currentPlayerIndex, 1);
      expect(resumed.status, GameStatus.rolling);
      expect(resumed.diceRolledThisTurn, isFalse);
    });

    test('solo release skips five human turns after cancellation', () {
      final players = [_twoHumanPlayers().first,
        LudoPlayer(id:'B', color:PlayerColorEnum.yellow, type:PlayerType.bot)];
      final g = LudoController(players:players,teamMode:false,random:_StubRandom([0]));
      addTearDown(g.dispose);
      expect(g.releaseOfferCount, 2);
      g.answerReleaseOffer(false);
      for (int i=0; i<6; i++) {
        expect(g.releaseOfferCount, 0);
        g.rollDice(autoAdvanceOnNoMove:false);
        g.passTurnAfterNoMove();
        expect(g.releaseOfferCount, 0);
        g.rollDice(autoAdvanceOnNoMove:false);
        g.passTurnAfterNoMove();
      }
      expect(g.releaseOfferCount, 2);
      g.answerReleaseOffer(true);
      expect(g.currentPlayer.coins.where((c)=>c.pathIndex==0).length,2);
      expect(g.releaseOfferCount,0);
      g.restart();
      for (final coin in g.currentPlayer.coins.take(3)) {
        coin.pathIndex = LudoPaths.totalSteps;
      }
      expect(g.releaseOfferCount,1);
      g.answerReleaseOffer(true);
      expect(g.currentPlayer.coins.last.pathIndex,0);
      expect(g.currentPlayer.finishedCount,3);
    });
    test('first roll of first player uses random generator rather than fixed 6', () {
      // Stub RNG returns 0 (maps to 1) then 5 (maps to 6).
      final controller = LudoController(
        players: _twoHumanPlayers(),
        teamMode: false,
        random: _StubRandom([0, 5]),
      );
      addTearDown(controller.dispose);

      // First roll uses RNG (1), not a forced 6.
      expect(controller.rollDice(autoAdvanceOnNoMove: false), 1);
      expect(controller.validMoveCoinIds, isEmpty);
      controller.passTurnAfterNoMove();

      // Next roll uses RNG (6).
      expect(controller.rollDice(autoAdvanceOnNoMove: false), 6);

      // After restart, first roll still uses RNG (1).
      controller.restart();
      expect(controller.currentPlayerIndex, 0);
      expect(controller.rollDice(autoAdvanceOnNoMove: false), 1);
    });

    test('auto-advance timer notifies listeners when there are no legal moves', () async {
      // Stub RNG returns 5 -> die roll 6, then 1 -> die roll 2.
      final controller = LudoController(
        players: _twoHumanPlayers(),
        teamMode: false,
        random: _StubRandom([5, 1, 1]),
      );
      addTearDown(controller.dispose);

      // Turn 1: Player A rolls 6, moves out, then rolls 2 and moves.
      expect(controller.rollDice(), 6);
      controller.playCoin(controller.validMoveCoinIds.first);
      expect(controller.rollDice(), 2);
      controller.playCoin(controller.validMoveCoinIds.first);

      // Now Player B has all coins at base and rolls 2 -> no legal moves.
      expect(controller.currentPlayerIndex, 1);
      var notifications = 0;
      controller.addListener(() => notifications++);

      expect(controller.rollDice(), 2);
      expect(controller.validMoveCoinIds, isEmpty);
      expect(notifications, 1);

      // Wait past the 550ms no-move timer.
      await Future<void>.delayed(const Duration(milliseconds: 650));

      expect(notifications, 2);
      expect(controller.currentPlayerIndex, 0);
      expect(controller.diceRolledThisTurn, isFalse);
      expect(controller.status, GameStatus.rolling);
    });

    test('passTurnAfterNoMove advances turn even if a 6 has no valid moves', () {
      // Stub RNG returns 5 -> die roll 6.
      final players = _twoHumanPlayers();
      // Player A has three finished coins and one three steps from home.
      for (final coin in players[0].coins.take(3)) {
        coin.pathIndex = LudoPaths.totalSteps;
      }
      players[0].coins[3].pathIndex = 53;

      final controller = LudoController(
        players: players,
        teamMode: false,
        random: _StubRandom([5]),
      );
      addTearDown(controller.dispose);

      expect(controller.rollDice(autoAdvanceOnNoMove: false), 6);
      expect(controller.validMoveCoinIds, isEmpty);

      controller.passTurnAfterNoMove();
      expect(controller.currentPlayerIndex, 1);
      expect(controller.diceRolledThisTurn, isFalse);
      expect(controller.status, GameStatus.rolling);
    });
  });

  group('PlayerSetupScreen', () {
    testWidgets('2 player mode uses diagonal Red and Yellow slots', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: PlayerSetupScreen()));

      await tester.tap(find.text('2 Players'));
      await tester.pumpAndSettle();

      expect(find.text('Player A  •  Red'), findsOneWidget);
      expect(find.text('Player B  •  Yellow'), findsOneWidget);
      expect(find.text('Player B  •  Green'), findsNothing);

      // Tapping Start Game launches LudoGameScreen with Red and Yellow diagonally.
      await tester.scrollUntilVisible(find.text('Start Game'), 200);
      await tester.tap(find.text('Start Game'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('red_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('yellow_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('green_0')), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });

    testWidgets('4 players team mode hides player setup and shows it when deselected',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: PlayerSetupScreen()));

      // Initially 4 players, team mode off -> player setup is visible.
      expect(find.text('Players'), findsOneWidget);
      expect(find.text('Player A  •  Red'), findsOneWidget);
      expect(find.text('Player D  •  Blue'), findsOneWidget);

      // Enable Team Mode -> hides Players section and shows Team preview.
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(find.text('Players'), findsNothing);
      expect(find.text('Player A  •  Red'), findsNothing);
      expect(find.text('Team A'), findsOneWidget);
      expect(find.text('Team B'), findsOneWidget);

      // Deselect Team Mode -> shows Players section again.
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(find.text('Players'), findsOneWidget);
      expect(find.text('Player A  •  Red'), findsOneWidget);
      expect(find.text('Player D  •  Blue'), findsOneWidget);

      // Re-enable Team Mode and Start Game -> all 4 players should be human.
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Start Game'), 200);
      await tester.tap(find.text('Start Game'));
      await tester.pumpAndSettle();

      final gameScreen = tester.widget<LudoGameScreen>(
        find.byType(LudoGameScreen),
      );
      expect(gameScreen.teamMode, isTrue);
      expect(gameScreen.players.length, 4);
      expect(
        gameScreen.players.every((p) => p.type == PlayerType.human),
        isTrue,
      );
    });
  });

  group('LudoGameScreen turn progression', () {
    testWidgets('passes turn to next player when rolled dice has no legal moves',
        (tester) async {
      // Sequence: roll 6 (Player A moves out), roll 2 (Player A moves), roll 2 (Player B has no move).
      final rng = _StubRandom([5, 1, 1]);
      await tester.pumpWidget(
        MaterialApp(
          home: LudoGameScreen(
            players: _twoHumanPlayers(),
            teamMode: false,
            teams: const [],
            random: rng,
          ),
        ),
      );

      expect(find.text("Player A's turn"), findsOneWidget);

      // Roll 1 (6) for Player A.
      await tester.tap(find.byType(DiceWidget));
      await _pumpFor(tester, const Duration(milliseconds: 950));
      expect(find.text('Tap a highlighted coin to move'), findsOneWidget);

      // Move first valid coin (red_0).
      await tester.tap(find.byKey(const ValueKey('red_0')));
      await tester.pumpAndSettle();

      // Player A gets bonus roll -> rolls 2 and moves red_0.
      await tester.tap(find.byType(DiceWidget));
      await _pumpFor(tester, const Duration(milliseconds: 950));
      await tester.tap(find.byKey(const ValueKey('red_0')));
      await tester.pumpAndSettle();

      // Now it's Player B's turn (all coins in base).
      expect(find.text("Player B's turn"), findsOneWidget);

      // Player B rolls 2 -> no legal moves -> should pass back to Player A cleanly.
      await tester.tap(find.byType(DiceWidget));
      await _pumpFor(tester, const Duration(milliseconds: 950));
      expect(find.text('No valid moves — passing turn'), findsOneWidget);

      await _pumpFor(tester, const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.text("Player A's turn"), findsOneWidget);
      expect(find.text('Tap the dice to roll'), findsOneWidget);
    });

    testWidgets('bot turn passes cleanly when bot rolls with no legal moves',
        (tester) async {
      final players = [
        LudoPlayer(id: 'A', color: PlayerColorEnum.red, type: PlayerType.human),
        LudoPlayer(id: 'B', color: PlayerColorEnum.yellow, type: PlayerType.bot),
      ];
      final rng = _StubRandom([5, 1, 1]);
      await tester.pumpWidget(
        MaterialApp(
          home: LudoGameScreen(
            players: players,
            teamMode: false,
            teams: const [],
            random: rng,
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      // Human A: roll 6 -> move red_0 -> roll 2 -> move red_0 -> pass to Bot B.
      await tester.tap(find.byType(DiceWidget));
      await _pumpFor(tester, const Duration(milliseconds: 950));
      await tester.tap(find.byKey(const ValueKey('red_0')));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DiceWidget));
      await _pumpFor(tester, const Duration(milliseconds: 950));
      await tester.tap(find.byKey(const ValueKey('red_0')));
      await tester.pump();
      // Bot B waits for the two-square move to finish before its turn starts.
      expect(find.text("Player A's turn"), findsOneWidget);
      expect(tester.widget<DiceWidget>(find.byType(DiceWidget)).enabled, isFalse);
      await _pumpFor(tester, const Duration(milliseconds: 350));
      expect(find.text("Player B's turn"), findsOneWidget);

      // Bot B waits 600ms + dice spin (~850ms) + 250ms + 450ms -> passes back to Human A.
      await _pumpFor(tester, const Duration(milliseconds: 2500));
      await tester.pumpAndSettle();

      expect(find.text("Player A's turn"), findsOneWidget);
      expect(find.text('Tap the dice to roll'), findsOneWidget);
    });

    testWidgets('pressing back shows confirmation dialog before exiting',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: PlayerSetupScreen()));

      await tester.scrollUntilVisible(find.text('Start Game'), 200);
      await tester.tap(find.text('Start Game'));
      await tester.pumpAndSettle();
      expect(find.byType(LudoGameScreen), findsOneWidget);

      expect(find.text('Release two coins?'), findsOneWidget);
      await tester.tap(find.text('Watch ad'));
      await tester.pumpAndSettle();
      // Tap AppBar back button -> confirmation dialog appears.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Exit Game?'), findsOneWidget);

      // Cancel keeps user on LudoGameScreen.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Exit Game?'), findsNothing);
      expect(find.byType(LudoGameScreen), findsOneWidget);

      // Trigger system back (maybePop) -> confirmation dialog appears again.
      final NavigatorState nav = tester.state(find.byType(Navigator));
      nav.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Exit Game?'), findsOneWidget);

      // Confirm Exit pops back to PlayerSetupScreen.
      await tester.tap(find.text('Exit'));
      await tester.pumpAndSettle();
      expect(find.byType(LudoGameScreen), findsNothing);
      expect(find.byType(PlayerSetupScreen), findsOneWidget);
    });

    testWidgets('pressing refresh shows confirmation dialog before restarting',
        (tester) async {
      final players = _twoHumanPlayers();
      final rng = _StubRandom([5, 1]);
      await tester.pumpWidget(
        MaterialApp(
          home: LudoGameScreen(
            players: players,
            teamMode: false,
            teams: const [],
            random: rng,
          ),
        ),
      );

      // Move Player A's red_0 out onto the board and advance to Player B.
      await tester.tap(find.byType(DiceWidget));
      await _pumpFor(tester, const Duration(milliseconds: 950));
      await tester.tap(find.byKey(const ValueKey('red_0')));
      await tester.pumpAndSettle();
      expect(players[0].coins[0].pathIndex, 0);

      await tester.tap(find.byType(DiceWidget));
      await _pumpFor(tester, const Duration(milliseconds: 950));
      await tester.tap(find.byKey(const ValueKey('red_0')));
      await tester.pumpAndSettle();
      expect(find.text("Player B's turn"), findsOneWidget);
      expect(players[0].coins[0].pathIndex, 2);

      // Tap refresh icon -> confirmation dialog appears; Cancel preserves game state.
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();
      expect(find.text('Restart Game?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Restart Game?'), findsNothing);
      expect(find.text("Player B's turn"), findsOneWidget);
      expect(players[0].coins[0].pathIndex, 2);

      // Tap refresh icon again and confirm Restart -> resets coins and turn to Player A.
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restart'));
      await tester.pumpAndSettle();

      expect(find.text("Player A's turn"), findsOneWidget);
      expect(players[0].coins[0].pathIndex, -1);
    });
  });
}

