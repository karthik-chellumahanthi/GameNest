import 'reward_test_setup.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:game_nest/main.dart';
import 'package:game_nest/games/arcade/catalog.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/arcade/session.dart';
import 'package:game_nest/games/jump_garden/jump_garden.dart';
import 'package:game_nest/games/snake/snake.dart';
import 'package:game_nest/games/number_merge/number_merge.dart';
import 'package:game_nest/games/mines/mines.dart';
import 'package:game_nest/games/sliding/sliding.dart';
import 'package:game_nest/games/color_connect/color_connect.dart';
import 'package:game_nest/games/connect_four/connect_four.dart';
import 'package:game_nest/games/boxes/boxes.dart';
import 'package:game_nest/games/word_search/word_search.dart';
import 'package:game_nest/games/tower/tower.dart';
import 'package:game_nest/games/bricks/bricks.dart';
import 'package:game_nest/games/block_blast/block_blast.dart';
import 'package:game_nest/games/gem_crush/gem_crush.dart';
import 'package:game_nest/games/tube_sort/tube_sort.dart';
import 'package:game_nest/games/solitaire/solitaire.dart';
import 'package:game_nest/games/nonogram/nonogram.dart';
import 'package:game_nest/games/checkers/checkers.dart';
import 'package:game_nest/games/reversi/reversi.dart';
import 'package:game_nest/games/sky_dash/sky_dash.dart';
import 'package:game_nest/services/ad_service.dart';
import 'package:game_nest/models/account_models.dart';
import 'package:game_nest/core/widgets/gameplay_banner_space.dart';

class _AlwaysDrop extends Fake implements Random {
  @override
  int nextInt(int max) => 0;
}

class _NoShuffle extends Fake implements Random {
  @override
  int nextInt(int max) => max - 1;
}

class _FallbackTubeSort extends TubeSort {
  _FallbackTubeSort(super.options, super.prefs);
  final _noShuffle = _NoShuffle();
  @override
  Random get random => _noShuffle;
}

class _GuaranteedDropBricks extends Bricks {
  _GuaranteedDropBricks(super.options, super.prefs);
  @override
  Random get random => _alwaysDrop;
  final _alwaysDrop = _AlwaysDrop();
}

void main() {
  configureRewardTests();
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  Setup defaults(GameSpec spec) => {
    for (final e in spec.settings.entries) e.key: e.value.first,
  };
  setUp(() async {
    rootBundle.evict('assets/arcade/words.json');
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  for (final (spec, aspect) in [(skyDashSpec, .72), (brickSpec, .74), (towerSpec, .78)]) {
  testWidgets('${spec.id} fits proportionally on short and tall screens', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 590);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ads = AdService.instance;
    ads.resetForTest();
    addTearDown(ads.resetForTest);
    await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Play'));
    await tester.tap(find.text('Play'));
    await tester.pump();
    final board = find.byKey(ValueKey('board_${spec.id}'));
    final original = tester.getRect(board);
    expect(original.bottom, lessThanOrEqualTo(tester.getTopLeft(find.byType(GameplayBannerSpace)).dy + .01));
    ads.syncPassEntitlement(
      pass: AdFreePassState(
        isActive: true, passType: 'lifetime', status: 'active',
        autoRenewing: false, includeFutureGames: false,
        coveredGameIds: [spec.id], excludedGameIds: const [],
      ),
      policy: PassPolicy.allowAll,
    );
    await tester.pump();
    expect(original.width / original.height, closeTo(aspect, .001));
    expect(tester.getSize(board).aspectRatio, closeTo(aspect, .001));
    expect(tester.getRect(board).width, greaterThan(original.width));
    ads.syncPassEntitlement(pass: AdFreePassState.empty, policy: PassPolicy.allowAll);
    await tester.pump();
    expect(tester.getRect(board), original);
    tester.view.physicalSize = const Size(390, 980);
    await tester.pump();
    expect(tester.getSize(board).aspectRatio, closeTo(aspect, .001));
    expect(tester.getSize(board).width, closeTo(374, .1));
  });
  }

  test('Snake Hard and Endless use the same pace and max cap as Medium', () {
    for (final (eaten, interval) in [(0, .22), (10, .195), (30, 1 / 6)]) {
      for (final mode in ['Medium', 'Hard', 'Endless']) {
        final game = Snake({...defaults(snakeSpec), 'Mode': mode}, prefs)
          ..eaten = eaten
          ..food = 0;
        final startingCell = game.body.first;
        game.tick(interval - .001);
        expect(game.body.first, startingCell, reason: mode);
        game.tick(.002);
        expect(game.body.first, startingCell + 1, reason: mode);
      }
    }
  });

  test('snake rejects reversal, grows, awards bonuses and wraps', () {
    final g = Snake({...defaults(snakeSpec), 'Mode': 'Endless'}, prefs);
    g.up(Offset.zero, const Offset(-1, 0));
    g.food = g.body.first + 1;
    g.eaten = 4;
    g.gold = true;
    g.advance();
    expect(g.score, 75);
    expect(g.body.length, 4);
    expect(g.body.contains(g.food), false);
    g.body
      ..clear()
      ..addAll([15, 14, 13]);
    g.advance();
    expect(g.body.first, 0);
  });
  test('2048 changes only on valid moves and restores undo', () {
    final g = NumberMerge(defaults(numberSpec), prefs);
    g.board.restore([2, 2, 2, 2, ...List.filled(12, 0)]);
    g.move(-1, 0);
    expect(g.score, 8);
    expect(g.board.take(2), [4, 4]);
    final resumed = NumberMerge(g.options, prefs);
    expect(resumed.board, g.board);
    resumed.actions.last.$2();
    expect(resumed.board.take(4), [2, 2, 2, 2]);
    resumed.board.restore([2, ...List.filled(15, 0)]);
    resumed.move(-1, 0);
    expect(resumed.board.where((v) => v != 0).length, 1);
  });
  testWidgets('Minesweeper Hard fits a portrait board above the banner', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 830);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    AdService.instance.resetForTest();
    addTearDown(AdService.instance.resetForTest);
    await tester.pumpWidget(const MaterialApp(home: ArcadeScreen(minesSpec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    final board = tester.getRect(find.byKey(const ValueKey('board_mines')));
    final banner = tester.getTopLeft(find.byType(GameplayBannerSpace));
    expect(board.width / 16, closeTo(board.height / 30, .01));
    expect(board.bottom, lessThanOrEqualTo(banner.dy + .01));
    expect(board.width / 16, greaterThan((390 - 16) / 30));
    await tester.tapAt(board.bottomRight - Offset(board.width / 32, board.height / 60));
    await tester.pump();
    final state = SavedRound.read(prefs, 'mines', {'Mode': 'Hard'})!['state'];
    expect(state['bombs'], hasLength(99));
    expect(state['open'], contains(479));
  });

  test('mines first tap safe, correct count, flags optional for victory', () {
    final g = Mines(defaults(minesSpec), prefs);
    g.reveal(40);
    expect(g.bombs.length, 10);
    expect(g.bombs.contains(40), false);
    for (int i = 0; i < 81; i++) {
      if (!g.bombs.contains(i)) g.reveal(i);
    }
    expect(g.result, 'Field cleared!');
  });
  test('sliding shuffle always has a legal route to the solution', () {
    for (final mode in slidingSpec.settings['Mode']!) {
      final g = Sliding({...defaults(slidingSpec), 'Mode': mode}, prefs);
      expect(g.solved, false);
      while (g.trail.isNotEmpty && !g.finished) {
        g.play(g.trail.last);
      }
      expect(g.solved, true);
    }
  });
  test(
    'sliding moves tiles when swiped toward blank and ignores wrong swipes',
    () {
      final g = Sliding(defaults(slidingSpec), prefs);
      // Force blank to center (4) on 3x3 board: [1, 2, 3, 4, 0, 6, 7, 8, 5]
      g.tiles = [1, 2, 3, 4, 0, 6, 7, 8, 5];
      // Swipe left tile (3) away from blank (leftward): no move
      g.down(g.center(3));
      g.drag(g.center(3) + const Offset(-0.2, 0));
      g.up(g.center(3) + const Offset(-0.2, 0), const Offset(-0.2, 0));
      expect(g.blank, 4);
      expect(g.moves, 0);

      // Swipe left tile (3) right toward blank (4) during drag -> moves immediately
      g.down(g.center(3));
      g.drag(g.center(4));
      expect(g.blank, 3);
      expect(g.moves, 1);
      g.up(g.center(4), g.center(4) - g.center(3));
      expect(g.blank, 3);
      expect(g.moves, 1);

      // Fast flick from top-left tile (0) down into blank (3) triggers on up
      g.down(g.center(0));
      g.up(g.center(3), g.center(3) - g.center(0));
      expect(g.blank, 0);
      expect(g.moves, 2);
    },
  );
  test('computer finds win and completes horizontal connection', () {
    final g = Four({...defaults(fourSpec), 'Mode': 'Hard computer'}, prefs);
    for (final c in [0, 3, 0, 4, 1, 5, 1]) {
      g.place(c);
    }
    final col = g.choose();
    expect([2, 6], contains(col));
    g.place(col);
    expect(g.line.length, 4);
    expect(g.finished, true);
  });
  test('shared edge claims two boxes and keeps turn', () {
    final g = Boxes(defaults(boxesSpec), prefs);
    final shared = g.sides(0).toSet().intersection(g.sides(1).toSet()).single;
    for (final e in {...g.sides(0), ...g.sides(1)}..remove(shared)) {
      g.play(e);
    }
    final turn = g.turn;
    g.play(shared);
    expect(g.scores[turn - 1], 2);
    expect(g.turn, turn);
  });
  for (final mode in ['Two players', 'Hard computer']) {
    testWidgets('Connect Four positions Undo and gates continuation in $mode', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.reset);
      await prefs.setStringList('four_history', ['Earlier match']);
      final game = Four({...defaults(fourSpec), 'Mode': mode}, prefs)
        ..place(0)
        ..place(3)
        ..animation = 0;
      final spec = GameSpec(
        fourSpec.id,
        fourSpec.title,
        fourSpec.emoji,
        fourSpec.description,
        fourSpec.settings,
        (_, _) => game,
      );
      await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
      await tester.pumpAndSettle();
      final play = find.text('Play');
      await tester.scrollUntilVisible(play, 180);
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.byTooltip('Undo')).dy,
        closeTo(tester.getCenter(find.text('Player 1 to drop')).dy, 16),
      );

      for (final column in [0, 4, 1, 5, 1, 6]) {
        game.place(column);
      }
      await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
      final watchAd = find.text('Watch ad to continue');
      if (!game.bot) {
        expect(watchAd, findsNothing);
        return;
      }

      await tester.tap(watchAd);
      await tester.pumpAndSettle();
      expect(game.history, [35, 38, 28, 39]);
      expect(game.player, 1);
      expect(game.wins, [0, 0]);
      expect(game.roundResult, isEmpty);
      expect(prefs.getStringList('four_history'), ['Earlier match']);
      for (final column in [1, 5, 1, 6]) {
        game.place(column);
      }
      await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
      expect(game.finished, isTrue);
      expect(watchAd, findsNothing);
    });
  }
  test('Connect Four human wins do not offer a rewind', () {
    final game = Four({...defaults(fourSpec), 'Mode':'Easy computer'}, prefs);
    for (final col in [0,1,0,1,0,1,0]) { game.place(col); }
    expect(game.finished, isTrue);
    expect(game.canContinueAfterGameOver, isFalse);
  });
  test('all bundled color puzzles have valid full-cover solutions', () {
    final json = File('assets/arcade/color_levels.json').readAsStringSync();
    ColorConnect.read(json);
    final data = jsonDecode(json) as Map;
    var count = 0;
    for (final entry in data.entries) {
      final n = int.parse(entry.key);
      for (final paths in entry.value) {
        final cells = <int>{};
        for (final path in paths) {
          int? last;
          for (final int i in path) {
            expect(i, inInclusiveRange(0, n * n - 1));
            expect(cells.add(i), true);
            if (last != null) {
              expect((i % n - last % n).abs() + (i ~/ n - last ~/ n).abs(), 1);
            }
            last = i;
          }
        }
        expect(cells.length, n * n);
        count++;
      }
    }
    expect(count, 300);
    final g = ColorConnect(defaults(colorSpec), prefs);
    for (final path in g.solution) {
      g.down(g.center(path.first));
      for (final i in path.skip(1)) {
        g.drag(g.center(i));
      }
      g.up(g.center(path.last), Offset.zero);
    }
    expect(g.finished, true);
  });
  test('word dictionaries place every word and accept reverse selection', () {
    WordSearch.read(File('assets/arcade/words.json').readAsStringSync());
    expect(wordSpec.settings.containsKey('Language'), false);
    for (final mode in wordSpec.settings['Mode']!) {
      for (final collection in wordSpec.settings['Collection']!) {
        final g = WordSearch({
          ...defaults(wordSpec),
          'Mode': mode,
          'Collection': collection,
          'Clock': 'Daily',
        }, prefs);
        for (final w in g.words) {
          final p = g.placed[w]!;
          expect(p.map((i) => g.letters[i]).join(), w);
          g.down(g.center(p.last));
          g.up(g.center(p.first), Offset.zero);
        }
        expect(g.finished, true);
      }
    }
  });
  test('tower perfect streak and missed stack', () {
    final g = Tower(defaults(towerSpec), prefs);
    for (int i = 0; i < 5; i++) {
      g.x = g.blocks.last.left;
      g.up(Offset.zero, Offset.zero);
    }
    expect(g.score, 25);
    expect(g.blocks.last.width, closeTo(Tower.initialWidth, 1e-9));
    for (var i = 0; i < 30; i++) {
      g.x = g.blocks.last.left;
      g.up(Offset.zero, Offset.zero);
    }
    expect(g.blocks.last.width, closeTo(Tower.initialWidth, 1e-9));
    final start = g.x;
    g.tick(.1);
    expect(g.x, isNot(start));
    g.x = g.blocks.last.left + .12;
    g.up(Offset.zero, Offset.zero);
    final reduced = g.blocks.last.width;
    for (var i = 0; i < 5; i++) {
      g.x = g.blocks.last.left;
      g.up(Offset.zero, Offset.zero);
    }
    expect(g.blocks.last.width, closeTo(reduced + .07, 1e-9));
    g.x = 1;
    g.up(Offset.zero, Offset.zero);
    expect(g.finished, true);
    final score = g.score;
    final height = g.blocks.length;
    final lastBlock = g.blocks.last;
    g.continueAfterGameOver();
    expect(g.finished, isFalse);
    expect(g.score, score);
    expect(g.blocks, hasLength(height));
    expect(g.blocks.last.top, lastBlock.top);
    expect(
      g.blocks.last.width,
      closeTo((lastBlock.width + Tower.initialWidth) / 2, 1e-9),
    );
    g.x = 1;
    g.up(Offset.zero, Offset.zero);
    expect(g.canContinueAfterGameOver, isFalse);
  });
  test('Brick Breaker caps heart spawns even when the first heart is missed', () {
    final game = _GuaranteedDropBricks(defaults(brickSpec), prefs);
    int breakBrick(Bricks game) {
      final brick = game.bricks.firstWhere((b) => b.hp == 1);
      game.balls
        ..clear()
        ..add(Ball(brick.base.center, Offset.zero));
      game.tick(0);
      return game.drops.single.$2;
    }

    expect(breakBrick(game), 3);
    game.drops.clear();
    expect(breakBrick(game), isNot(3));
    game.level++;
    game.buildLevel();
    expect(breakBrick(game), isNot(3));
    game.drops.clear();
    game.result = 'Game over';
    game.continueAfterGameOver();
    expect(breakBrick(game), isNot(3));
    expect(breakBrick(_GuaranteedDropBricks(defaults(brickSpec), prefs)), 3);
  });

  test('Brick Breaker starts with one heart and can restore it once', () {
    final g = Bricks(defaults(brickSpec), prefs);
    expect(g.lives, 1);
    g.balls.add(Ball(const Offset(.5, .88), const Offset(0, .6)));
    g.tick(.05);
    expect(g.balls.single.v.dy, lessThan(0));
    void miss() {
      g.balls
        ..clear()
        ..add(Ball(const Offset(.1, 1.01), const Offset(0, .8)));
      g.tick(.05);
    }

    g.level = 2;
    g.buildLevel();
    g.score = 70;
    g.bricks.removeLast();
    final remainingBricks = List.of(g.bricks);
    miss();
    expect(g.finished, true);
    expect(g.canContinueAfterGameOver, true);
    g.continueAfterGameOver();
    expect(g.finished, false);
    expect(g.lives, 1);
    expect(g.level, 2);
    expect(g.score, 70);
    expect(g.bricks, remainingBricks);
    miss();
    expect(g.finished, true);
    expect(g.canContinueAfterGameOver, false);
  });
  test('block blast deals 3 pieces, places valid blocks and clears lines', () {
    final g = BlockBlast(defaults(blockBlastSpec), prefs);
    expect(g.traySnapshot.where((p) => p != null).length, 3);
    final first = g.traySnapshot.first!;
    expect(g.placePiece(0, 0, 0), true);
    expect(g.score, first.length * 10);
    expect(g.placePiece(0, 0, 0), false);
    expect(g.finished, false);
  });
  test('gem crush rejects invalid swaps and cascades valid matches', () {
    final g = GemCrush(defaults(gemCrushSpec), prefs);
    final board = List.generate(64, (i) => ((i ~/ 8) * 3 + (i % 8)) % 6);
    // Row 0: 0, 1, 2, 3, 4, 5, 0, 1
    // Row 1: 3, 4, 5, 0, 1, 2, 3, 4
    // Force a clean match at (0,0) swapped with (1,0): make (0,1)=5, (0,2)=5 and (1,0)=5, (0,0)=2
    board[0] = 2;
    board[1] = 5;
    board[2] = 5;
    board[8] = 5;
    g.loadTestBoard(board);
    // Adjacent non-matching swap at bottom right is rejected without losing moves
    final startMoves = g.movesLeft;
    expect(g.swapCells(54, 55, instant: true), false);
    expect(g.movesLeft, startMoves);
    // Valid match-3 swap succeeds
    expect(g.swapCells(0, 8, instant: true), true);
    expect(g.movesLeft, startMoves - 1);
    expect(g.score, greaterThan(0));
  });
  testWidgets('Tube Sort rewards an extra tube and confirms resetting it', (tester) async {
    final game = TubeSort(defaults(tubeSortSpec), prefs);
    final spec = GameSpec(tubeSortSpec.id, tubeSortSpec.title, tubeSortSpec.emoji,
        tubeSortSpec.description, tubeSortSpec.settings, (_, _) => game);
    await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    final count = game.tubeCount;
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    await tap('+1 Tube');
    await tap('Cancel');
    expect(game.tubeCount, count);
    await tap('+1 Tube');
    await tap('Watch ad');
    expect(game.tubeCount, count + 1);
    expect(find.text('+1 Tube'), findsNothing);
    await tap('Reset');
    await tap('Cancel');
    expect(game.tubeCount, count + 1);
    await tap('Reset');
    await tap('Reset');
    expect(game.tubeCount, count);
    expect(find.text('+1 Tube'), findsOneWidget);
  });
  test('tube sort fallback can be solved on every difficulty', () {
    for (final mode in tubeSortSpec.settings['Mode']!) {
      final game = _FallbackTubeSort({'Mode': mode}, prefs);
      final colors = game.tubeCount - 2;
      expect(game.pour(0, colors), 1);
      for (int i = colors - 1; i >= 1; i--) {
        expect(game.pour(i, (i + 1) % colors), 1);
      }
      expect(game.pour(colors, 1), 1);
      expect(game.finished, isTrue);
    }
  });
  test('tube sort pours matching layers, undoes, and solves', () {
    final g = TubeSort(defaults(tubeSortSpec), prefs);
    g.loadTestTubes([
      [0, 0, 0, 1],
      [1, 1, 1, 0],
      [],
      [],
    ]);
    // Can pour 1 from tube 0 into empty tube 2
    expect(g.pour(0, 2), 1);
    expect(g.moves, 1);
    expect(g.continuous, isTrue);
    g.tick(.23);
    expect(g.continuous, isFalse);
    expect(g.needsTick, isFalse);
    // Can pour 0 from tube 1 onto 0s in tube 0
    expect(g.pour(1, 0), 1);
    // Cannot pour mismatched color 1 from tube 2 into full 0-tube 0
    expect(g.canPour(2, 0), false);
    g.undo();
    expect(g.moves, 1);
    expect(g.canPour(1, 0), true);
    expect(g.actions.first.$1, TubeSort.rewardedUndoLabel);
    expect(g.canUndo, isTrue);
    g.actions.first.$2();
    expect(g.moves, 0);
    expect(g.canUndo, isFalse);
    g.resetPuzzle();
    expect(g.actions.first.$1, 'Undo (1)');
    expect(g.moves, 0);
    expect(g.pour(0, 2), 1);
    expect(g.canUndo, isTrue);
    g.undo();
    expect(g.moves, 0);
    g.pour(0, 2);
    g.addExtraTube();
    expect(g.tubeCount, 5);
    g.pour(1, 0);
    g.pour(2, 1);
    expect(g.finished, true);
  });
  test('solitaire deals standard Klondike piles, moves cards, and undoes', () {
    final g = Solitaire(defaults(solitaireSpec), prefs);
    expect(g.stockCards.length, 24);
    expect(g.tableauPiles.length, 7);
    expect(g.tableauPiles.last.length, 7);
    g.drawFromStock();
    expect(g.wasteCards.length, 1);
    g.undo();
    expect(g.wasteCards, isEmpty);

    // Deterministic near-win check
    final foundations = [
      for (int s = 0; s < 4; s++)
        [
          for (int r = 1; r <= (s == 0 ? 12 : 13); r++)
            PlayingCard(s, r, faceUp: true),
        ],
    ];
    g.loadTestState(
      waste: [PlayingCard(0, 13, faceUp: true)],
      foundations: foundations,
    );
    expect(g.canPlaceOnFoundation(PlayingCard(0, 13, faceUp: true), 0), true);
    expect(g.tableauPiles.first, isEmpty);
    expect(g.wasteCards.length, 1);
  });
  test(
    'nonogram computes clues, penalizes mistakes in 3 Lives, and solves',
    () {
      final g = Nonogram(defaults(nonogramSpec), prefs);
      g.loadTestPuzzle([
        true,
        true,
        false,
        true,
        false,
        true,
        false,
        true,
        false,
      ]);
      expect(g.rowClues[0], [2]);
      expect(g.rowClues[1], [1, 1]);
      // Mark X never costs a life
      g.applyCell(2, forceCross: true);
      expect(g.lives, 3);
      // Wrong fill costs a life
      expect(g.applyCell(4), false);
      expect(g.lives, 2);
      // Correct fills solve puzzle
      for (int i = 0; i < 9; i++) {
        if (g.solutionSnapshot[i]) g.applyCell(i);
      }
      expect(g.finished, true);
    },
  );
  test('checkers enforces captures, multi-jump chains, and crowning', () {
    final g = Checkers({
      ...defaults(checkersSpec),
      'Mode': 'Two players',
    }, prefs);
    final board = List.filled(64, 0);
    // Put P1 man at (4,1)=33, P2 men at (3,2)=26 and (1,4)=12
    board[33] = 1;
    board[26] = -1;
    board[12] = -1;
    // Also place a harmless piece for P2 at (0,7) so opponent remains alive if needed
    board[7] = -1;
    g.loadTestBoard(board, turn: 1);
    // First jump 33 -> 19 (capturing 26)
    expect(g.makeInteractiveMove(33, 19), true);
    expect(g.forcedChainCell, 19);
    expect(g.turn, 1);
    // Second jump 19 -> 5 (capturing 12) crowns king and ends turn
    expect(g.makeInteractiveMove(19, 5), true);
    expect(g.boardSnapshot[5], 2);
    expect(g.forcedChainCell, null);
    expect(g.turn, 2);
  });
  test('reversi flips outflanked discs and switches turns', () {
    final g = Reversi({...defaults(reversiSpec), 'Mode': 'Two players'}, prefs);
    expect(g.legalMovesFor(g.boardSnapshot, 1).length, 4);
    // Initial P2 at (3,3)=27, P1 at (3,4)=28 & (4,3)=35, P2 at (4,4)=36 -> (2,3)=19 flips (3,3)
    expect(g.playCell(19), 1);
    expect(g.boardSnapshot[27], 1);
    expect(g.continuous, isTrue);
    g.tick(.23);
    expect(g.continuous, isFalse);
    expect(g.needsTick, isFalse);
    expect(g.turn, 2);
    expect(g.finished, false);
  });
  test('sky dash hovers, flaps upward, and crashes on ground', () {
    final g = SkyDash(defaults(skyDashSpec), prefs);
    expect(g.started, false);
    final before = g.birdY;
    g.flap();
    expect(g.started, true);
    g.tick(0.05);
    expect(g.birdY, lessThan(before));
    for (int i = 0; i < 60; i++) {
      g.tick(0.05);
    }
    expect(g.finished, true);
  });
  testWidgets('Sliding Puzzle opens the gallery only after Watch ad', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/image_picker');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var pickerCalls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'pickImage');
      pickerCalls++;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: ArcadeScreen(slidingSpec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Picture'));
    await tester.pumpAndSettle();
    final choose = find.text('Choose gallery picture');
    await tester.tap(choose);
    await tester.pumpAndSettle();
    expect(pickerCalls, 0);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(pickerCalls, 0);
    await tester.tap(choose);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watch ad'));
    await tester.pumpAndSettle();
    expect(pickerCalls, 1);
    // The picker was cancelled. Retry without watching or spending again.
    await tester.tap(choose);
    await tester.pumpAndSettle();
    expect(pickerCalls, 2);
    expect(find.text('Watch ad'), findsNothing);
  });

  testWidgets('2048 shows Undo above the board and Continue on the result', (
    tester,
  ) async {
    final game = NumberMerge(defaults(numberSpec), prefs);
    game.board.restore([1024, 1024, ...List.filled(14, 0)]);
    final spec = GameSpec(
      numberSpec.id,
      numberSpec.title,
      numberSpec.emoji,
      numberSpec.description,
      numberSpec.settings,
      (_, _) => game,
    );
    await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pump();
    final board = find.byKey(ValueKey('board_${spec.id}'));
    await tester.drag(board, const Offset(-120, 0));
    await tester.pumpAndSettle();

    final undo = find.widgetWithText(FilledButton, 'Undo');
    final keepPlaying = find.widgetWithText(FilledButton, 'Continue');
    expect(tester.getCenter(undo).dy, lessThan(tester.getTopLeft(board).dy));
    expect(
      tester.getRect(board).contains(tester.getCenter(keepPlaying)),
      isTrue,
    );
    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(keepPlaying, findsNothing);
    expect(game.board.take(2), [1024, 1024]);

    await tester.drag(board, const Offset(-120, 0));
    await tester.pumpAndSettle();
    await tester.tap(keepPlaying);
    await tester.pumpAndSettle();
    expect(game.continued, isTrue);
    expect(keepPlaying, findsNothing);
  });

  testWidgets('Minesweeper confirms hints and undoes one losing tap', (
    tester,
  ) async {
    final game = Mines(defaults(minesSpec), prefs)..started = true;
    game.bombs.addAll(List.generate(10, (i) => i));
    game.open.add(10);
    game.flags.addAll([0, 79, 80]);
    final spec = GameSpec(
      minesSpec.id,
      minesSpec.title,
      minesSpec.emoji,
      minesSpec.description,
      minesSpec.settings,
      (_, _) => game,
    );
    await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pump();

    final hint = find.widgetWithText(FilledButton, 'Hint');
    await tester.tap(hint);
    await tester.pumpAndSettle();
    expect(game.open, {10});
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(game.open, {10});

    await tester.tap(hint);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(game.open.length, greaterThan(1));
    expect(game.open.intersection(game.bombs), isEmpty);

    final open = Set.of(game.open);
    final flags = Set.of(game.flags);
    final bombs = Set.of(game.bombs);
    final board = find.byKey(const ValueKey('board_mines'));
    Future<void> hitMine() async {
      final rect = tester.getRect(board);
      await tester.tapAt(
        rect.topLeft + game.center(1).scale(rect.width, rect.height),
      );
      await tester.pump();
    }

    await hitMine();
    final continueButton = find.text('Watch ad to continue');
    await tester.tap(continueButton);
    await tester.pump();
    expect(game.finished, isFalse);
    expect(game.open, open);
    expect(game.flags, flags);
    expect(game.bombs, bombs);
    await hitMine();
    expect(game.finished, isTrue);
    expect(continueButton, findsNothing);
  });

  testWidgets('2048 ad continue clears and saves the lowest tiles', (
    tester,
  ) async {
    final game = NumberMerge(defaults(numberSpec), prefs)..score = 120;
    final stuckBoard = List.generate(16, (i) => (i + i ~/ 4).isEven ? 2 : 4);
    game.board.restore(stuckBoard);
    game.check();
    final spec = GameSpec(
      numberSpec.id,
      numberSpec.title,
      numberSpec.emoji,
      numberSpec.description,
      numberSpec.settings,
      (_, _) => game,
    );
    await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    final watchAd = find.text('Watch ad to continue');
    await tester.tap(watchAd);
    await tester.pumpAndSettle();
    expect(watchAd, findsNothing);
    expect(game.finished, isFalse);
    final expected = stuckBoard.map((tile) => tile == 2 ? 0 : tile);
    expect(game.board, orderedEquals(expected));
    expect(game.score, 120);
    final restored = NumberMerge(game.options, prefs);
    expect(restored.board, orderedEquals(expected));
    expect(restored.score, 120);
    restored.board.restore(stuckBoard);
    restored.check();
    expect(restored.canContinueAfterGameOver, isFalse);
    restored.continueAfterGameOver();
    expect(restored.board, orderedEquals(stuckBoard));

    restored.replay();
    final fresh = NumberMerge(game.options, prefs);
    fresh.board.restore(stuckBoard);
    fresh.check();
    expect(fresh.canContinueAfterGameOver, isTrue);
  });

  testWidgets('Snake keeps its length and offers one continue per run', (
    tester,
  ) async {
    final game = Snake(defaults(snakeSpec), prefs)..score = 40;
    game.body
      ..clear()
      ..addAll([143, 142, 141, 140]);
    game.advance();
    var started = false;
    final spec = GameSpec(
      snakeSpec.id,
      snakeSpec.title,
      snakeSpec.emoji,
      snakeSpec.description,
      snakeSpec.settings,
      (options, prefs) {
        if (started) return Snake(options, prefs);
        started = true;
        return game;
      },
    );
    await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    final watchAd = find.text('Watch ad to continue');
    await tester.tap(watchAd);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(watchAd, findsNothing);
    expect(game.finished, isFalse);
    expect(game.body, hasLength(4));
    expect(game.score, 40);
    expect(game.body, isNot(contains(game.food)));

    await tester.pump(const Duration(milliseconds: 260));
    for (var i = 0; i < 20 && !game.finished; i++) {
      await tester.pump(const Duration(milliseconds: 260));
    }
    expect(game.finished, isTrue);
    expect(watchAd, findsNothing);
    await tester.tap(find.text('Play again'));
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 260));
    }
    expect(watchAd, findsOneWidget);
  });

  test('a nearly full Hard Snake board has a safe respawn', () {
    final game = Snake({...defaults(snakeSpec), 'Mode': 'Hard'}, prefs)
      ..result = Snake.gameOverResult;
    final length = 256 - game.rocks.length - 1;
    game.body
      ..clear()
      ..addAll(List.generate(length, (i) => i));
    game.continueAfterGameOver();
    expect(game.body.toSet(), hasLength(length));
    expect(game.body.any(game.rocks.contains), isFalse);
    for (var i = 1; i < game.body.length; i++) {
      expect(game.distance(game.body[i - 1], game.body[i]), 1);
    }
    game.advance();
    expect(game.result, 'Board complete!');
  });

  testWidgets('a completed arcade puzzle shows Next level on the board', (
    tester,
  ) async {
    final game = JumpGarden(defaults(jumpGardenSpec), prefs)..pegs = {0, 1};
    final spec = GameSpec(
      jumpGardenSpec.id,
      jumpGardenSpec.title,
      jumpGardenSpec.emoji,
      jumpGardenSpec.description,
      jumpGardenSpec.settings,
      (_, _) => game,
    );
    await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pump();
    final board = find.byKey(ValueKey('board_${spec.id}'));
    final rect = tester.getRect(board);
    Offset position(int cell) =>
        rect.topLeft + game.center(cell).scale(rect.width, rect.height);
    await tester.tapAt(position(0));
    await tester.pump();
    await tester.tapAt(position(2));
    await tester.pumpAndSettle();

    final next = find.widgetWithText(FilledButton, 'Next level');
    expect(tester.getRect(board), rect);
    expect(rect.contains(tester.getCenter(next)), isTrue);
    expect(tester.getCenter(next).dy, closeTo(rect.center.dy, 40));
    expect(
      tester.getSize(next).height,
      tester.getSize(find.widgetWithText(OutlinedButton, 'Play again')).height,
    );
    expect(find.widgetWithText(OutlinedButton, 'Play again'), findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(game.level, 1);
    expect(game.finished, isFalse);
    expect(next, findsNothing);
  });

  testWidgets('Snake turns when swiping anywhere on screen outside the board', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final game = Snake(defaults(snakeSpec), prefs);
    final spec = GameSpec(
      snakeSpec.id,
      snakeSpec.title,
      snakeSpec.emoji,
      snakeSpec.description,
      snakeSpec.settings,
      (_, _) => game,
    );
    await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pump();
    final boardRect = tester.getRect(find.byKey(const ValueKey('board_snake')));
    expect(boardRect.bottom, lessThan(640));

    // Swipe down well below the Snake board -> turns downward cleanly
    await tester.dragFrom(Offset(180, boardRect.bottom + 2), const Offset(0, 60));
    await tester.pump();
    expect((game.nx, game.ny), (0, 1));
    game.advance();

    // Swipe left above the board -> turns leftward cleanly
    await tester.dragFrom(const Offset(180, 80), const Offset(-60, 0));
    await tester.pump();
    expect((game.nx, game.ny), (-1, 0));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Brick Breaker repaints paddle drags and ball motion without rebuilding the board', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ArcadeScreen(brickSpec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pump();
    final board = find.byKey(const ValueKey('board_bricks'));
    final paint = find.descendant(of: board, matching: find.byType(CustomPaint));
    CustomPainter painter() => tester.widget<CustomPaint>(paint).painter!;
    var paintsRequested = 0;
    final initial = painter();
    initial.addListener(() => paintsRequested++);
    final gesture = await tester.startGesture(tester.getCenter(board));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(painter(), same(initial));
    expect(paintsRequested, greaterThan(0));
    await gesture.up();
    await tester.tap(board);
    await tester.pump();
    expect(find.text('Tap to launch'), findsNothing);
    final launched = painter();
    paintsRequested = 0;
    launched.addListener(() => paintsRequested++);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(painter(), same(launched));
    expect(paintsRequested, greaterThan(0));
    await tester.pumpWidget(const SizedBox());
  });

  for (final daily in [colorSpec, wordSpec]) {
    testWidgets('${daily.title} daily completion shows Task completed and Setup', (tester) async {
      final spec = GameSpec(daily.id, daily.title, daily.emoji, daily.description,
          daily.settings, (options, storage) {
        if (daily == colorSpec) {
          final game = ColorConnect({...options, 'Puzzle': 'Daily'}, storage);
          game.paths = [for (final path in game.solution) List.of(path)];
          game.check();
          return game;
        }
        final game = WordSearch({...options, 'Clock': 'Daily'}, storage);
        game.found.addAll(game.placed);
        game.result = 'All words found!';
        return game;
      });
      await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      expect(find.text('Task completed'), findsOneWidget);
      await tester.tap(find.text('View board'));
      await tester.pumpAndSettle();
      expect(find.text('Task completed'), findsNothing);
      expect(find.byKey(ValueKey('board_${daily.id}')), findsOneWidget);
      await tester.tap(find.text('Show result'));
      await tester.pumpAndSettle();
      expect(find.text('Task completed'), findsOneWidget);
      expect(find.text('Play again'), findsNothing);
      expect(find.text('Play next'), findsNothing);
      await tester.tap(find.text('Setup'));
      await tester.pumpAndSettle();
      expect(find.text('Play'), findsOneWidget);
    });
  }

  testWidgets('arcade setup screens do not ask for player names', (
    tester,
  ) async {
    for (final spec in [fourSpec, checkersSpec, reversiSpec]) {
      await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
      await tester.pumpAndSettle();
      expect(find.text('Player 1'), findsNothing);
      expect(find.text('Player 2'), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
    }
  });

  for (final spec in arcadeGames) {
    testWidgets('${spec.title} launches from its home card and plays', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const GameNestApp());
      final card = find.text(spec.title);
      await tester.scrollUntilVisible(card, 250);
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await tester.pumpAndSettle();
      final play = find.widgetWithText(FilledButton, 'Play');
      await tester.scrollUntilVisible(
        play,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(play);
      await tester.pumpAndSettle();
      await tester.tap(play);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byTooltip('Pause'), findsOneWidget);
      final board = find.byKey(ValueKey('board_${spec.id}'));
      final startingBounds = tester.getRect(board);
      if (const {'color_connect', 'word_search', 'sliding', 'nonogram'}.contains(spec.id)) {
        expect(find.text('Hint'), findsNothing);
      }
      if ([
        'pipe_garden',
        'lamp_circuit',
        'gem_crush',
        'mines',
        'solitaire',
      ].contains(spec.id)) {
        await tester.tap(find.widgetWithText(FilledButton, 'Hint'));
        await tester.pumpAndSettle();
        expect(find.text('Watch ad'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Watch ad'), findsNothing);
      }
      if (spec.id == 'bricks') {
        expect(
          tester.getBottomLeft(find.text('Tap to launch')).dy,
          lessThanOrEqualTo(tester.getTopLeft(board).dy),
        );
      }
      if (spec.id == 'mines') {
        final hint = find.widgetWithText(FilledButton, 'Hint');
        expect(
          tester.getBottomLeft(hint).dy,
          lessThanOrEqualTo(tester.getTopLeft(board).dy),
        );
        final flagMode = find.widgetWithText(OutlinedButton, 'Flag mode');
        expect(
          tester.getBottomLeft(flagMode).dy,
          lessThanOrEqualTo(tester.getTopLeft(board).dy),
        );
        await tester.longPress(board);
        await tester.pump();
        expect(find.textContaining('⚑ 9'), findsOneWidget);
      } else {
        await tester.tap(board);
        await tester.pump();
      }
      expect(
        tester.getRect(board),
        startingBounds,
        reason: '${spec.title} must not move its board after the first input',
      );
      if (find.byTooltip('Pause').evaluate().isEmpty) {
        await tester.tap(find.text('Play again'));
        await tester.pump();
      }
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      final resume = find.widgetWithText(FilledButton, 'Resume');
      final appBarBottom = tester.getBottomLeft(find.byType(AppBar)).dy;
      final bannerSpace = tester.widget<Scaffold>(find.byType(Scaffold))
          .bottomNavigationBar!;
      final bannerRect = tester.getRect(find.byWidget(bannerSpace));
      expect(bannerRect.height, 116);
      expect(bannerRect.bottom, tester.view.physicalSize.height);
      expect(
        tester.getCenter(resume).dy,
        closeTo((appBarBottom + bannerRect.top) / 2, 1),
      );
      await tester.pumpWidget(const SizedBox());
    });
  }
}
