import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/ludo/dice_widget.dart';
import 'package:game_nest/games/ludo/ludo_board.dart';
import 'package:game_nest/games/ludo/ludo_controller.dart';
import 'package:game_nest/games/ludo/ludo_game_screen.dart';
import 'package:game_nest/games/ludo/ludo_models.dart';
import 'package:game_nest/games/ludo/ludo_motion.dart';
import 'package:game_nest/games/ludo/ludo_save.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reward_test_setup.dart';

LudoController _rolled(
  int red,
  int die, {
  int yellow = -1,
  bool finishing = false,
  bool bot = false,
}) {
  final game = LudoController.match([
    bot ? PlayerType.bot : PlayerType.human,
    PlayerType.human,
  ], teamMode: false);
  final other = finishing ? LudoPaths.totalSteps : -1;
  final data = {
    ...game.snapshot(),
    'positions': [red, other, other, other, yellow, -1, -1, -1],
    'rolled': true,
    'die': die,
  };
  game.dispose();
  return LudoController.restore(data);
}

Future<void> _mount(
  WidgetTester tester,
  LudoController game, {
  LudoSave? save,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: LudoGameScreen(
        players: game.players,
        teamMode: false,
        teams: game.teams,
        match: game,
        save: save,
      ),
    ),
  );
}

const red = ValueKey('red_0');
const yellow = ValueKey('yellow_0');

Offset _center(WidgetTester tester, Key key) {
  final board = tester.getRect(find.byType(LudoBoard));
  return (tester.getCenter(find.byKey(key)) - board.topLeft) /
      (board.width / kGridSize);
}

void _at(WidgetTester tester, Key key, double x, double y) {
  expect((_center(tester, key) - Offset(x, y)).distance, lessThan(.01));
}

void main() {
  configureRewardTests();
  const step = Duration(milliseconds: LudoMotion.stepMs);

  testWidgets(
    'every safe square selects the current color across the whole stack',
    (tester) async {
      final match = LudoController.match(
        List.filled(4, PlayerType.human),
        teamMode: true,
      );
      addTearDown(match.dispose);
      const size = 300.0;
      const cell = size / kGridSize;
      for (final square in [
        ...LudoPaths.startIndex.values,
        ...LudoPaths.extraSafeIndices,
      ]) {
        for (final player in match.players) {
          player.coins.first.pathIndex =
              (square - LudoPaths.startIndex[player.color]!) % 52;
        }
        for (var turn = 0; turn < 4; turn++) {
          final game = LudoController.restore({
            ...match.snapshot(),
            'turn': turn,
            'rolled': true,
            'die': 1,
          });
          addTearDown(game.dispose);
          final taps = <LudoCoin>[];
          await tester.pumpWidget(
            MaterialApp(
              home: Center(
                child: LudoBoard(
                  controller: game,
                  boardSize: size,
                  onCoinTap: taps.add,
                ),
              ),
            ),
          );
          final active = game.currentPlayer.coins.first;
          final center =
              tester.getTopLeft(find.byType(LudoBoard)) +
              LudoLayout.centerOf(active) * cell;
          for (final offset in const [
            Offset.zero,
            Offset(-9, -9),
            Offset(9, -9),
            Offset(-9, 9),
            Offset(9, 9),
          ]) {
            await tester.tapAt(center + offset);
          }
          expect(
            taps,
            List.filled(5, active),
            reason: 'square $square, turn $turn',
          );
        }
      }
    },
  );

  testWidgets('a tap over an opponent moves just one of two friendly coins', (
    tester,
  ) async {
    // Red 8 and yellow 34 occupy the same star.
    final initial = _rolled(8, 2, yellow: 34);
    initial.players.first.coins[1].pathIndex = 8;
    final game = LudoController.restore(initial.snapshot());
    initial.dispose();
    await _mount(tester, game);
    final target = tester.getCenter(find.byKey(yellow));
    await tester.tapAt(target);
    await tester.pump();
    await tester.tapAt(target);
    await tester.pumpAndSettle();
    expect(game.players.first.coins.map((c) => c.pathIndex), [10, 8, -1, -1]);
    expect(game.players.last.coins.first.pathIndex, 34);
    expect(game.currentPlayerIndex, 1);
    expect(game.diceRolledThisTurn, isFalse);
  });

  testWidgets('a stack cannot steal taps from a neighboring legal move', (
    tester,
  ) async {
    final initial = _rolled(8, 1, yellow: 34);
    initial.players.first.coins[1].pathIndex = 9;
    final game = LudoController.restore(initial.snapshot());
    initial.dispose();
    await _mount(tester, game);
    final board = tester.getRect(find.byType(LudoBoard));
    // One logical pixel above the star at (6, 2), inside the next cell.
    await tester.tapAt(
      board.topLeft +
          const Offset(6.5, 2) * (board.width / kGridSize) -
          const Offset(0, 1),
    );
    await tester.pumpAndSettle();
    expect(game.players.first.coins.map((c) => c.pathIndex), [8, 10, -1, -1]);
  });

  test(
    'all four colors follow the track and home lane to their own triangle',
    () {
      final match = LudoController.match(
        List.filled(4, PlayerType.human),
        teamMode: false,
      );
      addTearDown(match.dispose);
      for (final player in match.players) {
        final coin = player.coins.first;
        for (var from = 0; from + 6 <= LudoPaths.totalSteps; from++) {
          coin.pathIndex = from;
          final before = LudoLayout(match);
          coin.pathIndex += 6;
          final motion = LudoMotion.between(before, LudoLayout(match))!;
          expect(motion.duration, step * 6);
          final cursor = coin.copy();
          for (var i = 0; i <= 6; i++) {
            cursor.pathIndex = from + i;
            final actual = motion.paths[coin]!.transform(i / 6);
            expect(
              (actual - LudoLayout.centerOf(cursor)).distance,
              lessThan(.001),
            );
          }
          expect(coin.pathIndex, from + 6);
        }
        expect(coin.isFinished, isTrue);
        expect(LudoLayout.centerOf(coin), switch (player.color) {
          PlayerColorEnum.red => const Offset(6.5, 7.5),
          PlayerColorEnum.green => const Offset(7.5, 6.5),
          PlayerColorEnum.yellow => const Offset(8.5, 7.5),
          PlayerColorEnum.blue => const Offset(7.5, 8.5),
        });
      }
    },
  );

  test(
    'a long capture retraces all 50 squares at a faster pace, then enters the yard',
    () {
      final game = _rolled(20, 4, yellow: 50);
      addTearDown(game.dispose);
      final victim = game.players.last.coins.first;
      final before = LudoLayout(game);
      game.playCoin('red_0');
      final motion = LudoMotion.between(before, LudoLayout(game))!;
      final startMs = 4 * LudoMotion.stepMs + LudoMotion.capturePauseMs;
      final trackMs = LudoMotion.returnTrackMs(50);
      expect(LudoMotion.returnTrackMs(8), 8 * LudoMotion.stepMs);
      expect(trackMs / 50, lessThan(LudoMotion.stepMs));
      expect(
        motion.duration.inMilliseconds,
        startMs + trackMs + LudoMotion.yardMs,
      );
      final path = motion.paths[victim]!;
      final cursor = victim.copy();
      for (var i = 0; i <= 50; i++) {
        cursor.pathIndex = 50 - i;
        final t = (startMs + trackMs * i / 50) / motion.duration.inMilliseconds;
        expect(
          (path.transform(t) - LudoLayout.centerOf(cursor)).distance,
          lessThan(.001),
        );
      }
      expect(path.transform(1), const Offset(11, 11));
      expect(victim.isAtBase, isTrue);
    },
  );

  test(
    'captured stack members remain visible and return to separate slots',
    () {
      final game = _rolled(26, 4, yellow: 4);
      addTearDown(game.dispose);
      game.players.first.coins[1].pathIndex = 30;
      final victims = game.players.last.coins;
      victims[1].pathIndex = 4;
      final before = LudoLayout(game);
      game.playCoin('red_0');
      final motion = LudoMotion.between(before, LudoLayout(game))!;
      final first = motion.paths[victims[0]]!;
      final second = motion.paths[victims[1]]!;
      final midReturn =
          (6 * LudoMotion.stepMs + LudoMotion.capturePauseMs) /
          motion.duration.inMilliseconds;
      expect(
        (first.transform(midReturn) - second.transform(midReturn)).distance,
        greaterThan(.15),
      );
      expect(first.transform(1), const Offset(11, 11));
      expect(second.transform(1), const Offset(13, 11));
    },
  );

  test(
    'reward release moves both coins together and restart clears the board immediately',
    () {
      final game = LudoController.match([
        PlayerType.human,
        PlayerType.bot,
      ], teamMode: false);
      addTearDown(game.dispose);
      final before = LudoLayout(game);
      game.answerReleaseOffer(true);
      final after = LudoLayout(game);
      final motion = LudoMotion.between(before, after)!;
      expect(motion.duration.inMilliseconds, LudoMotion.yardMs);
      expect(motion.paths.length, 2);
      for (final coin in game.currentPlayer.coins.take(2)) {
        expect(
          motion.paths[coin]!.transform(0),
          before.positions[coin]!.center,
        );
        expect(motion.paths[coin]!.transform(1), after.positions[coin]!.center);
      }
      game.restart();
      expect(LudoMotion.between(after, LudoLayout(game)), isNull);
    },
  );

  testWidgets(
    'coins turn corners smoothly, stop during a pause and resume in place',
    (tester) async {
      await _mount(tester, _rolled(3, 4));
      await tester.tap(find.byKey(red));
      await tester.pump();
      _at(tester, red, 4.5, 6.5);
      await tester.pump(step);
      _at(tester, red, 5.5, 6.5);
      await tester.pump(step ~/ 2);
      expect(_center(tester, red).dx, closeTo(6, .06));
      expect(_center(tester, red).dy, closeTo(6, .06));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final pausedAt = _center(tester, red);
      await tester.pump(const Duration(seconds: 3));
      expect(_center(tester, red), pausedAt);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resume'));
      await tester.pump();
      await tester.pump(step ~/ 2);
      _at(tester, red, 6.5, 5.5);
      await tester.pump(step);
      _at(tester, red, 6.5, 4.5);
      await tester.pumpAndSettle();
      _at(tester, red, 6.5, 3.5);
    },
  );

  testWidgets(
    'a short capture waits for landing and returns at normal speed while the die stays locked',
    (tester) async {
      final save = LudoSave(await SharedPreferences.getInstance());
      final game = _rolled(26, 4, yellow: 4);
      await _mount(tester, game, save: save);
      await tester.tap(find.byKey(red));
      await tester.pump();
      final saved = save.read()!;
      expect(saved.players.first.coins.first.pathIndex, 30);
      expect(saved.players.last.coins.first.isAtBase, isTrue);
      expect(saved.currentPlayerIndex, 1);
      saved.dispose();

      for (var i = 1; i <= 4; i++) {
        await tester.pump(step);
        _at(tester, red, 13.5 - i, 8.5);
        _at(tester, yellow, 9.5, 8.5);
      }
      await tester.pump(
        const Duration(milliseconds: LudoMotion.capturePauseMs),
      );
      for (var i = 1; i <= 4; i++) {
        await tester.pump(step);
        _at(tester, yellow, 9.5 + i, 8.5);
        _at(tester, red, 9.5, 8.5);
      }
      expect(
        tester.widget<DiceWidget>(find.byType(DiceWidget)).enabled,
        isFalse,
      );
      await tester.tap(find.byType(DiceWidget));
      expect(game.diceRolledThisTurn, isFalse);
      await tester.pumpAndSettle();
      _at(tester, yellow, 11, 11);
      expect(
        tester.widget<DiceWidget>(find.byType(DiceWidget)).enabled,
        isTrue,
      );
      expect(find.text("Player B's turn"), findsOneWidget);
    },
  );

  testWidgets(
    'a bot also moves through each square, and restarting cancels its trip',
    (tester) async {
      final game = _rolled(3, 4, bot: true, yellow: 10);
      await _mount(tester, game);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(step);
      _at(tester, red, 5.5, 6.5);
      await tester.tap(find.byTooltip('Restart'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restart'));
      await tester.pump();
      _at(tester, red, 2, 2);
      expect(game.currentPlayerIndex, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('the win dialog waits until the last coin reaches its triangle', (
    tester,
  ) async {
    await _mount(tester, _rolled(53, 3, finishing: true));
    await tester.tap(find.byKey(red));
    await tester.pump();
    await tester.pump(step * 2);
    _at(tester, red, 5.5, 7.5);
    expect(find.text('Player A wins the game!'), findsNothing);
    await tester.pumpAndSettle();
    expect((_center(tester, red) - const Offset(6.5, 7.5)).distance, lessThan(.2));
    expect(find.text('Player A wins the game!'), findsOneWidget);
  });
}
