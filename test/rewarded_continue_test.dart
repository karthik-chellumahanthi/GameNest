import 'reward_test_setup.dart';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/arcade/session.dart';
import 'package:game_nest/games/balance_cargo/balance_cargo.dart';
import 'package:game_nest/games/beat_echo/beat_echo.dart';
import 'package:game_nest/games/block_blast/block_blast.dart';
import 'package:game_nest/games/checkers/checkers.dart';
import 'package:game_nest/games/nonogram/nonogram.dart';
import 'package:game_nest/games/orbit_hop/orbit_hop.dart';
import 'package:game_nest/games/parcel_sprint/parcel_sprint.dart';
import 'package:game_nest/games/reversi/reversi.dart';
import 'package:game_nest/games/shadow_courier/shadow_courier.dart';
import 'package:game_nest/games/signal_sort/signal_sort.dart';
import 'package:game_nest/games/sky_dash/sky_dash.dart';
import 'package:game_nest/games/word_search/word_search.dart';
import 'package:game_nest/games/sudoku/controllers/sudoku_controller.dart';
import 'package:game_nest/games/sudoku/screens/sudoku_screens.dart';
import 'package:provider/provider.dart';
import 'package:game_nest/games/emoji_pop/game_engine.dart';
import 'package:game_nest/games/emoji_pop/models.dart';

class _SeededBlocks extends BlockBlast {
  _SeededBlocks(super.options, super.prefs);
  final _seededRandom = Random(11);
  @override
  Random get random => _seededRandom;
}

void main() {
  configureRewardTests();
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  const classic = {'Mode': 'Classic'};
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  for (final height in [568.0, 844.0]) {
    testWidgets('Sudoku gameplay fits without scrolling at height $height', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(360, height);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final game = SudokuController()..initGame(difficulty: 'Easy');
      addTearDown(game.dispose);
      game.stopTimer();
      for (final state in ['playing', 'lost', 'won']) {
        game.gameOver = state != 'playing';
        game.levelComplete = state == 'won';
        await tester.pumpWidget(ChangeNotifierProvider.value(
          value: game,
          child: MaterialApp(home: SudokuGameScreenGame(key: ValueKey(state))),
        ));
        expect(find.byType(Scrollable), findsNothing);
        final control = find.text(state == 'playing' ? 'Restart' : 'Retry');
        final before = tester.getRect(control);
        expect(before.bottom, lessThan(height - 116));
        await tester.dragFrom(const Offset(180, 220), const Offset(0, -90));
        await tester.pump();
        expect(tester.getRect(control), before);
        expect(tester.takeException(), isNull);
      }
    });
  }

  void redeem(RewardedContinue game) {
    expect(game.canContinueAfterGameOver, isTrue);
    game.continueAfterGameOver();
    expect(game.finished, isFalse);
    expect(game.canContinueAfterGameOver, isFalse);
  }

  testWidgets('Sudoku restores one heart on the same timed attempt', (
    tester,
  ) async {
    final game = SudokuController()..initGame(difficulty: 'Easy');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: game,
        child: const MaterialApp(home: SudokuGameScreenGame()),
      ),
    );
    final editable = game.board.cells
        .expand((row) => row)
        .where((c) => !c.isInitial);
    final correct = editable.first, wrong = editable.last;
    game.setCellValue(
      correct.row,
      correct.col,
      game.board.solution[correct.row][correct.col],
    );
    final wrongNumber = game.board.solution[wrong.row][wrong.col] % 9 + 1;
    void mistake() => game.setCellValue(wrong.row, wrong.col, wrongNumber);
    await tester.pump(const Duration(seconds: 4));
    for (int i = 0; i < 3; i++) {
      mistake();
    }
    await tester.pump(const Duration(seconds: 2));
    final reward = find.text('Watch ad to continue');
    await tester.tap(reward);
    await tester.pump();
    expect(
      (game.hearts, game.elapsedSeconds, game.player.totalMistakes),
      (1, 4, 3),
    );
    expect(
      game.getCellValue(correct.row, correct.col),
      game.board.solution[correct.row][correct.col],
    );
    expect(game.getCellValue(wrong.row, wrong.col), wrongNumber);
    await tester.pump(const Duration(seconds: 1));
    expect(game.elapsedSeconds, 5);
    mistake();
    await tester.pump();
    expect(find.text('Game Over!'), findsOneWidget);
    expect(reward, findsNothing);
    await tester.tap(find.text('Retry'));
    for (int i = 0; i < 3; i++) {
      mistake();
    }
    await tester.pump();
    expect(reward, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    game.dispose();
  });

  test('Word Search rewards one Challenge timeout and keeps found paths', () {
    WordSearch.read(File('assets/arcade/words.json').readAsStringSync());
    for (final clock in ['Challenge', 'Daily', 'Relax']) {
      final g = WordSearch({
        'Mode': 'Easy',
        'Collection': 'Animals',
        'Clock': clock,
      }, prefs);
      void findWord(String w) {
        final path = g.placed[w]!;
        g.down(g.center(path.first));
        g.up(g.center(path.last), Offset.zero);
      }

      findWord(g.words.first);
      final found = Map.of(g.found), letters = List.of(g.letters);
      g.tick(181);
      if (clock == 'Challenge') {
        redeem(g);
        expect(g.remaining, 30);
        expect(g.letters, letters);
        expect(g.found, found);
        g.tick(29);
        expect(g.finished, isFalse);
        g.tick(1);
        expect(g.finished, isTrue);
        expect(g.canContinueAfterGameOver, isFalse);
      } else {
        expect(g.finished, isFalse);
        for (final w in g.words.skip(1)) {
          findWord(w);
        }
        expect(g.solved, isTrue);
        expect(g.canContinueAfterGameOver, isFalse);
      }
    }
  });

  testWidgets(
    'Emoji Pop restores one life after either loss and waits for Resume',
    (tester) async {
      final g = EmojiPopGame(screenWidth: 400, screenHeight: 600);
      addTearDown(g.dispose);
      for (final bomb in [true, false]) {
        g.startGame();
        g.gameState.score = 47;
        g.gameState.speedMultiplier = 1.3;
        void lose() {
          if (bomb) {
            g.tapEmoji(
              EmojiObject(x: 100, y: 100, type: EmojiType.bomb, speed: 150),
            );
          } else {
            g.gameState.lives = 1;
            g.activeEmojis.add(
              EmojiObject(x: 100, y: 600, type: EmojiType.apple, speed: 150),
            );
            g.update(.016);
          }
        }

        lose();
        expect(g.canContinueAfterGameOver, isTrue);
        g.continueAfterGameOver();
        expect(
          (g.gameState.score, g.gameState.lives, g.gameState.speedMultiplier),
          (47, 1, 1.3),
        );
        await tester.pump(const Duration(seconds: 3));
        expect(g.gameState.isPaused, isTrue);
        expect(g.activeEmojis, isEmpty);
        g.pauseGame();
        await tester.pump(const Duration(seconds: 1));
        expect(g.activeEmojis, isNotEmpty);
        lose();
        g.continueAfterGameOver();
        expect(g.gameState.isGameOver, isTrue);
        expect(g.canContinueAfterGameOver, isFalse);
      }
    },
  );

  testWidgets('Orbit Hop result offers one retry and replay refreshes it', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: ArcadeScreen(orbitHopSpec)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pump();
    final board = find.byKey(const ValueKey('board_orbit_hop'));
    final reward = find.text('Watch ad to continue');
    await tester.tap(board);
    await tester.pump();
    expect(
      find.text('Retry this orbit with your current streak.'),
      findsOneWidget,
    );
    await tester.tap(reward);
    await tester.pump();
    await tester.tap(board);
    await tester.pump();
    expect(find.text('Missed orbit'), findsOneWidget);
    expect(reward, findsNothing);
    await tester.tap(find.text('Play again'));
    await tester.pump();
    await tester.tap(board);
    await tester.pump();
    expect(reward, findsOneWidget);
  });

  test('Orbit Hop keeps the target, streak and reversed approach', () {
    final g = OrbitHop(classic, prefs)..score = 2;
    g.up(Offset.zero, Offset.zero);
    final target = g.target;
    redeem(g);
    expect(g.score, 2);
    expect(g.target, target);
    g.tick(.6);
    g.up(Offset.zero, Offset.zero);
    expect(g.score, 3);
  });

  test('Shadow Courier rewinds the capture and patrol turn', () {
    final g = ShadowCourier(classic, prefs);
    for (int attempt = 0; attempt < 2; attempt++) {
      for (final cell in [5, 9, 13]) {
        g.walk(cell);
      }
      expect(g.finished, isTrue);
      redeem(g);
      expect((g.player, g.moves), (9, 2));
      g.walk(13);
      expect(g.finished, isTrue);
      expect(g.canContinueAfterGameOver, isFalse);
      g.select(0);
    }
  });

  test('Shadow Courier rewinds past a trap to a winnable turn', () {
    final g = ShadowCourier(classic, prefs)..select(5);
    for (final cell in [15, 16, 21]) {
      g.walk(cell);
    }
    expect(g.finished, isFalse);
    expect([16, 21, 22].every(g.danger), isTrue);
    g.walk(21);
    redeem(g);
    expect((g.player, g.moves), (16, 2));
    for (final cell in [17, 22, 23, 24, 19]) {
      g.walk(cell);
    }
    expect(g.levelComplete, isTrue);
  });

  test('Shadow Courier skips a dead end even when waiting is safe once', () {
    final g = ShadowCourier(classic, prefs)..select(16);
    for (final cell in [29, 28, 27, 26, 20, 14, 15]) {
      g.walk(cell);
    }
    expect(g.danger(15), isFalse);
    g.walk(15);
    g.walk(15);
    redeem(g);
    expect((g.player, g.moves), (14, 6));
    for (final cell in [14, 20, 14, 13, 7, 1]) {
      g.walk(cell);
    }
    expect(g.levelComplete, isTrue);
  });

  test(
    'Parcel Sprint keeps the delivery state and grants exactly five steps',
    () {
      final g = ParcelSprint(classic, prefs);
      for (int i = 0; i < 4; i++) {
        g.walk(2);
        g.walk(1);
      }
      for (final cell in [0, 4, 8, 12]) {
        g.walk(cell);
      }
      final state = (g.player, g.stage, g.moves, g.lock, g.lockedCell);
      expect(g.stage, 2);
      redeem(g);
      g.continueAfterGameOver();
      expect((g.player, g.stage, g.moves, g.lock, g.lockedCell), state);
      expect(g.budget - g.moves, 5);
      for (final cell in [8, 12, 8, 12, 8]) {
        g.walk(cell);
      }
      expect(g.finished, isTrue);
      expect(g.canContinueAfterGameOver, isFalse);
      g.select(0);
      expect(g.budget, 12);
    },
  );

  test('Signal Sort recovers only one miss on the current routes', () {
    final g = SignalSort(classic, prefs);
    for (int i = 0; i < 10; i++) {
      g.resolve(true);
    }
    for (int i = 0; i < 3; i++) {
      g.resolve(false);
    }
    final next = g.token;
    redeem(g);
    expect(
      (g.score, g.mistakes, g.swapped, g.token, g.progress),
      (10, 2, true, next, 0.0),
    );
    g.resolve(false);
    expect(g.finished, isTrue);
    expect(g.canContinueAfterGameOver, isFalse);
  });

  test('Beat Echo replays the same round from the first beat', () {
    final g = BeatEcho({'Mode': 'Silent'}, prefs);
    void showSequence() {
      while (g.playing) {
        g.tick(1);
      }
    }

    showSequence();
    g.up(g.center(g.sequence.first), Offset.zero);
    showSequence();
    final sequence = List.of(g.sequence);
    g.up(g.center(sequence.first), Offset.zero);
    g.up(g.center((sequence.last + 1) % 4), Offset.zero);
    redeem(g);
    expect((g.score, g.input, g.playing), (1, 0, true));
    expect(g.sequence, sequence);
    showSequence();
    for (final pad in sequence) {
      g.up(g.center(pad), Offset.zero);
    }
    expect(g.score, 2);
    showSequence();
    g.up(g.center((g.sequence.first + 1) % 4), Offset.zero);
    expect(g.canContinueAfterGameOver, isFalse);
  });

  test('Balance Cargo restores the last stable load and both crates', () {
    final g = BalanceCargo(classic, prefs);
    void place(double x) {
      g.down(const Offset(.5, .2));
      g.up(Offset(x, .7), Offset.zero);
    }

    g.weight = 2;
    g.next = 4;
    place(.55);
    final loads = List.of(g.loads);
    final queue = (g.weight, g.next);
    place(.97);
    place(.82);
    g.tick(1.1);
    redeem(g);
    expect(g.loads, loads);
    expect((g.weight, g.next), queue);
    expect(g.score, 1);
    expect(g.dropsUntilOpen(4), 4);
    expect(g.dropsUntilOpen(7), 0);
    expect(g.dropsUntilOpen(6), 0);
    expect(g.danger, 0);
    place(.97);
    g.tick(1.1);
    expect(g.finished, isTrue);
    expect(g.canContinueAfterGameOver, isFalse);
  });

  test('Block Blast clears a minimum-size opening for the original tray', () {
    final g = _SeededBlocks(classic, prefs);
    bool place() {
      for (int slot = 0; slot < 3; slot++) {
        for (int cell = 0; cell < 64; cell++) {
          if (g.placePiece(slot, cell ~/ 8, cell % 8)) return true;
        }
      }
      return false;
    }

    for (int n = 0; n < 1000 && place(); n++) {}
    final old = g.boardSnapshot, tray = g.traySnapshot, score = g.score;
    int minimum = 64;
    for (final piece in tray.nonNulls) {
      for (int start = 0; start < 64; start++) {
        final row = start ~/ 8, col = start % 8;
        if (piece.any((p) => row + p.$1 >= 8 || col + p.$2 >= 8)) continue;
        final count = piece
            .where((p) => old[(row + p.$1) * 8 + col + p.$2] != 0)
            .length;
        minimum = min(minimum, count);
      }
    }
    expect(minimum, greaterThan(0));
    redeem(g);
    expect(
      g.boardSnapshot.where((v) => v == 0).length -
          old.where((v) => v == 0).length,
      minimum,
    );
    expect(g.traySnapshot, tray);
    expect(g.score, score);
    expect(place(), isTrue);
    for (int n = 0; n < 1000 && place(); n++) {}
    expect(g.finished, isTrue);
    expect(g.canContinueAfterGameOver, isFalse);
  });

  test('Block Blast timeout gives 30 seconds on the same board', () {
    final g = BlockBlast({'Mode': 'Timed'}, prefs);
    g.placePiece(0, 0, 0);
    final board = g.boardSnapshot, tray = g.traySnapshot, points = g.score;
    g.tick(91);
    redeem(g);
    expect(g.boardSnapshot, board);
    expect(g.traySnapshot, tray);
    expect(g.score, points);
    g.tick(29);
    expect(g.finished, isFalse);
    g.tick(1);
    expect(g.finished, isTrue);
    expect(g.canContinueAfterGameOver, isFalse);
    g.replay();
    g.tick(91);
    expect(g.canContinueAfterGameOver, isTrue);
  });

  test('Nonogram keeps marked cells and time, and gives one life', () {
    final g = Nonogram({'Mode': '3 Lives'}, prefs)
      ..loadTestPuzzle([true, false, true, false])
      ..tick(12)
      ..applyCell(0);
    for (int i = 0; i < 3; i++) {
      g.applyCell(1);
    }
    redeem(g);
    expect(g.status, contains('12s'));
    expect(g.lives, 1);
    g.applyCell(2);
    expect(g.result, contains('Solved'));
    expect(g.canContinueAfterGameOver, isFalse);
    g.replay();
    g.loadTestPuzzle([true, false, true, false]);
    for (int i = 0; i < 3; i++) {
      g.applyCell(1);
    }
    redeem(g);
    g.applyCell(1);
    expect(g.finished, isTrue);
    expect(g.canContinueAfterGameOver, isFalse);
    final free = Nonogram({'Mode': 'Free Logic'}, prefs)
      ..loadTestPuzzle([true, false, true, false]);
    free.applyCell(0);
    free.applyCell(2);
    expect(free.finished, isTrue);
    expect(free.canContinueAfterGameOver, isFalse);
  });

  test('Checkers rewinds two full turns per side only against a bot', () {
    final board = List.filled(64, 0)
      ..[40] = 1
      ..[10] = -1;
    for (final mode in ['Two players', 'Easy computer', 'Hard computer']) {
      final g = Checkers({'Mode': mode}, prefs)..loadTestBoard(board);
      void lose() {
        for (final (from, to) in [(40, 33), (10, 17), (33, 26), (17, 35)]) {
          expect(g.makeInteractiveMove(from, to), isTrue);
        }
      }

      lose();
      expect(g.finished, isTrue);
      if (mode == 'Two players') {
        expect(g.canContinueAfterGameOver, isFalse);
        continue;
      }
      redeem(g);
      expect(g.boardSnapshot, board);
      expect(g.turn, 1);
      lose();
      expect(g.canContinueAfterGameOver, isFalse);
    }
  });

  test('Reversi restores flipped discs and a human turn', () {
    final board = List.filled(64, 2)
      ..[0] = 0
      ..[2] = 1
      ..[3] = 0
      ..[11] = 1;
    for (final mode in ['Two players', 'Easy computer', 'Hard computer']) {
      final g = Reversi({'Mode': mode}, prefs)..loadTestBoard(board);
      void lose() {
        expect(g.playCell(0), greaterThan(0));
        expect(g.playCell(3), greaterThan(0));
      }

      lose();
      expect(g.finished, isTrue);
      if (mode == 'Two players') {
        expect(g.canContinueAfterGameOver, isFalse);
        continue;
      }
      redeem(g);
      expect(g.boardSnapshot, board);
      expect(g.turn, 1);
      lose();
      expect(g.canContinueAfterGameOver, isFalse);
    }
  });

  test('Checkers treats a forced capture chain as one turn on a rewind', () {
    final board = List.filled(64, 0)
      ..[56] = 1
      ..[49] = -1
      ..[35] = -1
      ..[19] = -1
      ..[10] = -1;
    final g = Checkers({'Mode': 'Easy computer'}, prefs)..loadTestBoard(board);
    expect(g.makeInteractiveMove(56, 42), isTrue);
    expect(g.forcedChainCell, 42);
    expect(g.makeInteractiveMove(42, 28), isTrue);
    expect(g.makeInteractiveMove(19, 37), isTrue);
    redeem(g);
    expect(g.boardSnapshot, board);
    expect(g.forcedChainCell, isNull);
  });

  test('Checkers offers a quiet-move draw rewind and skips a human win', () {
    final g = Checkers({'Mode': 'Easy computer'}, prefs);
    final kings = List.filled(64, 0)
      ..[56] = 2
      ..[7] = -2;
    g.loadTestBoard(kings);
    for (int i = 0; i < 15; i++) {
      for (final (from, to) in [(56, 49), (7, 14), (49, 56), (14, 7)]) {
        expect(g.makeInteractiveMove(from, to), isTrue);
      }
    }
    expect(g.result, contains('Draw'));
    redeem(g);
    expect(g.turn, 1);
    final win = List.filled(64, 0)
      ..[33] = 1
      ..[26] = -1;
    g.replay();
    g.loadTestBoard(win);
    expect(g.makeInteractiveMove(33, 19), isTrue);
    expect(g.finished, isTrue);
    expect(g.canContinueAfterGameOver, isFalse);
  });

  test('Reversi offers a drawn final board and skips a human win', () {
    for (final draw in [true, false]) {
      final board = List.filled(64, 2)..[0] = 0;
      board.fillRange(2, draw ? 32 : 33, 1);
      final g = Reversi({'Mode': 'Easy computer'}, prefs)..loadTestBoard(board);
      expect(g.playCell(0), 1);
      expect(g.finished, isTrue);
      if (draw) {
        expect(g.result, contains('Draw'));
        redeem(g);
        expect(g.boardSnapshot, board);
      } else {
        expect(g.canContinueAfterGameOver, isFalse);
      }
    }
  });

  test('Rewinds respect skipped turns and intermediate jumps', () {
    int index(List<int> turns) => humanRewindIndex(turns, (p) => p);
    expect(index([1, 0, 0, 2, 1, 2]), 0);
    expect(index([1, 2, 2, 1, 2]), 3);
    expect(index([1, 2, 2, 2]), -1);
  });

  for (final mode in skyDashSpec.settings['Mode']!) {
    test('Sky Dash waits for a fresh flap after a $mode crash', () {
      final g = SkyDash({'Mode': mode}, prefs);
      void crash() {
        g.flap();
        for (int i = 0; i < 90; i++) {
          g.tick(.05);
        }
        expect(g.finished, isTrue);
      }

      crash();
      final points = (g.score, g.coins);
      redeem(g);
      expect((g.score, g.coins), points);
      expect(g.started, isFalse);
      for (int i = 0; i < 100; i++) {
        g.tick(.05);
      }
      expect(g.finished, isFalse);
      crash();
      expect(g.canContinueAfterGameOver, isFalse);
      g.replay();
      crash();
      expect(g.canContinueAfterGameOver, isTrue);
    });
  }
}
