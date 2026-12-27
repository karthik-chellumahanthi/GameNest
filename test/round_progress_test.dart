import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/arcade/catalog.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/arcade/session.dart';
import 'package:game_nest/games/block_blast/block_blast.dart';
import 'package:game_nest/games/boxes/boxes.dart';
import 'package:game_nest/games/bricks/bricks.dart';
import 'package:game_nest/games/bubble_blast/bubble_blast.dart';
import 'package:game_nest/games/checkers/checkers.dart';
import 'package:game_nest/games/color_connect/color_connect.dart';
import 'package:game_nest/games/gem_crush/gem_crush.dart';
import 'package:game_nest/games/ludo/ludo_controller.dart';
import 'package:game_nest/games/ludo/ludo_models.dart';
import 'package:game_nest/games/ludo/ludo_save.dart';
import 'package:game_nest/games/ludo/player_setup_screen.dart';
import 'package:game_nest/games/mines/mines.dart';
import 'package:game_nest/games/nonogram/nonogram.dart';
import 'package:game_nest/games/reversi/reversi.dart';
import 'package:game_nest/games/sliding/sliding.dart';
import 'package:game_nest/games/sliding/puzzle_picture.dart';
import 'package:game_nest/games/snake/snake.dart';
import 'package:game_nest/games/solitaire/solitaire.dart';
import 'package:game_nest/games/tube_sort/tube_sort.dart';
import 'package:game_nest/games/word_search/word_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reward_test_setup.dart';

void main() {
  configureRewardTests();
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  setUpAll(() {
    WordSearch.read(File('assets/arcade/words.json').readAsStringSync());
    ColorConnect.read(
      File('assets/arcade/color_levels.json').readAsStringSync(),
    );
  });
  setUp(() async {
    prefs = await SharedPreferences.getInstance();
  });

  Setup defaults(GameSpec spec) => {
    for (final e in spec.settings.entries) e.key: e.value.first,
  };

  Future<T> reload<T extends SavedRound>(T game) async {
    expect(game.finished, isFalse);
    expect(await game.saveRound(), isTrue);
    final spec = arcadeGames.singleWhere((s) => s.id == game.id);
    final settings = SavedRound.lastSetup(prefs, spec)!;
    final loaded = spec.start(settings, prefs) as T;
    loaded.restoreRound(SavedRound.read(prefs, game.id, settings)!);
    expect(loaded.snapshot(), equals(game.snapshot()));
    return loaded;
  }

  test('Solitaire keeps the deal, draws and undo stack', () async {
    final game = Solitaire({'Mode': 'Draw 3'}, prefs);
    final original = jsonEncode(game.snapshot());
    game.drawFromStock();
    game.showHint();
    game.tick(.2);
    final loaded = await reload(game);
    loaded.undo();
    expect(jsonEncode(loaded.snapshot()), original);
  });

  test(
    'Tube Sort keeps extra tube, paid undo state and original reset board',
    () async {
      final game = TubeSort(defaults(tubeSortSpec), prefs);
      final initial = game.tubesSnapshot;
      game.pour(0, 4);
      game.undo();
      game.addExtraTube();
      game.pour(1, 6);
      final loaded = await reload(game);
      expect(loaded.actions.first.$1, TubeSort.rewardedUndoLabel);
      loaded.undo();
      expect(loaded.tubesSnapshot.last, isEmpty);
      loaded.resetPuzzle();
      expect(loaded.tubesSnapshot, initial);
      expect(loaded.actions.first.$1, 'Undo (1)');
    },
  );

  test('Minesweeper rotates old Hard saves only once and preserves clues', () async {
    final game = Mines({'Mode': 'Hard'}, prefs);
    game.restoreSnapshot({
      'bombs': List.generate(99, (i) => i),
      'open': [99],
      'flags': [0, 479],
      'flagMode': true,
      'continued': true,
      'time': 42.5,
    });
    expect((game.rows, game.columns, game.count), (30, 16, 99));
    expect(game.open, {156});
    expect(game.flags, {15, 464});
    expect(game.bombs, contains(15));
    expect(game.around(156).where(game.bombs.contains), hasLength(4));
    final restored = await reload(game);
    expect(restored.open, {156});
    expect(restored.time, 42.5);
    restored.reveal(restored.bombs.firstWhere((i) => !restored.flags.contains(i)));
    expect(restored.canContinueAfterGameOver, isFalse);
  });

  test(
    'custom Minesweeper retains flags, time, layout and spent continue',
    () async {
      final game = Mines({
        'Mode': 'Custom',
        'Rows': '10',
        'Columns': '11',
        'Mines': '45',
      }, prefs);
      game.flag(1);
      game.reveal(0);
      game.tick(8.5);
      final mine = game.bombs.firstWhere((n) => n != 1);
      game.reveal(mine);
      game.continueAfterGameOver();
      final loaded = await reload(game);
      loaded.reveal(mine);
      expect(loaded.canContinueAfterGameOver, isFalse);
      await loaded.saveRound();
      expect(prefs.containsKey(loaded.saveKey), isFalse);
    },
  );

  test(
    'Nonogram keeps the generated solution, marks, lives and timer',
    () async {
      final game = Nonogram(defaults(nonogramSpec), prefs);
      game.applyCell(game.solutionSnapshot.indexOf(true));
      game.applyCell(game.solutionSnapshot.indexOf(false));
      game.toggleTool();
      game.tick(8);
      final loaded = await reload(game);
      expect(loaded.lives, 2);
      expect(loaded.isCrossTool, isTrue);
    },
  );

  test('Sliding Puzzle restores moves, elapsed time and undo', () async {
    final game = Sliding({'Mode': 'Hard', 'Tiles': 'Picture'}, prefs);
    final original = List.of(game.tiles);
    game.play(
      game.neighbors.firstWhere(
        (i) =>
            game.blank != game.tiles.length - 2 || i != game.tiles.length - 1,
      ),
    );
    game.tick(6);
    final loaded = await reload(game);
    loaded.actions.firstWhere((a) => a.$1 == 'Undo').$2();
    expect(loaded.tiles, original);
    expect(loaded.time, 6);
  });

  test(
    'Word Search keeps reverse highlights and the spent timeout reward',
    () async {
      final game = WordSearch({
        ...defaults(wordSpec),
        'Clock': 'Challenge',
      }, prefs);
      final path = game.placed[game.words.first]!;
      game.down(game.center(path.last));
      game.up(game.center(path.first), Offset.zero);
      expect(game.found.length, 1);
      game.tick(181);
      game.continueAfterGameOver();
      game.tick(6);
      final loaded = await reload(game);
      expect(loaded.remaining, 24);
      loaded.tick(25);
      expect(loaded.canContinueAfterGameOver, isFalse);
    },
  );

  test(
    'Color Connect restores drawn paths and rejects yesterday’s daily save',
    () async {
      final game = ColorConnect({
        ...defaults(colorSpec),
        'Puzzle': 'Daily',
      }, prefs);
      final path = game.solution.first;
      game.down(game.center(path.first));
      for (final cell in path.skip(1)) {
        game.drag(game.center(cell));
      }
      game.up(game.center(path.last), Offset.zero);
      expect((await reload(game)).paths.first, path);
      final data = SavedRound.read(prefs, game.id, game.options)!;
      data['day'] = '2001-01-01';
      await prefs.setString(game.saveKey, jsonEncode(data));
      expect(SavedRound.read(prefs, game.id, game.options), isNull);
      expect(prefs.containsKey(game.saveKey), isFalse);
    },
  );

  test(
    'Dots and Boxes restores ownership, scores and the extra turn',
    () async {
      final game = Boxes(defaults(boxesSpec), prefs);
      for (final edge in game.sides(0)) {
        game.play(edge);
      }
      final loaded = await reload(game);
      expect(loaded.scores, game.scores);
      expect(loaded.turn, game.turn);
    },
  );

  test('Checkers and Reversi retain turn and undo', () async {
    final game = Checkers(defaults(checkersSpec), prefs);
    final before = game.boardSnapshot;
    final move = game.legalMovesForPlayer(before, 1).first;
    expect(game.makeInteractiveMove(move.from, move.to), isTrue);
    final loaded = await reload(game);
    loaded.undo();
    expect(loaded.boardSnapshot, before);
    final discs = Reversi(defaults(reversiSpec), prefs);
    final start = discs.boardSnapshot;
    discs.playCell(discs.legalMovesFor(start, 1).keys.first);
    final restored = await reload(discs);
    restored.undo();
    expect(restored.boardSnapshot, start);
  });

  test('Block Blast restores the tray, board and timed clock', () async {
    final game = BlockBlast({'Mode': 'Timed'}, prefs);
    expect(game.placePiece(0, 0, 0), isTrue);
    game.tick(3);
    await reload(game);
  });

  test(
    'Endless Snake keeps the same body, heading, score and food across skins',
    () async {
      final game = Snake({'Mode': 'Endless', 'Skin': 'Jade'}, prefs);
      game.food = game.body.first + 1;
      game.tick(.23);
      expect(game.body.length, 4);
      game.up(Offset.zero, const Offset(0, -1));
      final loaded = await reload(game);
      expect(loaded.ny, -1);
      expect(
        game.saveKey,
        SavedRound.keyFor('snake', {'Mode': 'Endless', 'Skin': 'Gold'}),
      );
    },
  );

  test(
    'Endless Bubble Blast resumes an in-flight shot and negative ceiling rows',
    () async {
      final game = BubbleBlast({'Mode': 'Endless'}, prefs);
      game.ceiling = -1;
      game.bubbles[(-1, 0)] = 0;
      game.down(const Offset(.45, .2));
      game.up(const Offset(.45, .2), Offset.zero);
      game.tick(.02);
      final loaded = await reload(game);
      expect(loaded.shot, isNotNull);
      for (int i = 0; i < 100 && loaded.continuous; i++) {
        loaded.tick(.05);
      }
      expect(loaded.shot, isNull);
    },
  );

  test('Endless Gem Crush restores a falling cascade and settles', () async {
    final game = GemCrush({'Mode': 'Endless'}, prefs);
    bool swapped = false;
    for (int i = 0; i < 64 && !swapped; i++) {
      swapped = game.swapCells(i, i + 1) || game.swapCells(i, i + 8);
    }
    expect(swapped, isTrue);
    game.tick(.05);
    final loaded = await reload(game);
    for (int i = 0; i < 100 && loaded.continuous; i++) {
      loaded.tick(.05);
    }
    expect(loaded.canOfferHint, isTrue);
    loaded.showHint();
    loaded.tick(.3);
    final hinted = await reload(loaded);
    expect(hinted.snapshot()['hintTime'], closeTo(1.7, .001));
  });

  void clearBrickLevel(Bricks game) {
    final last = game.bricks.firstWhere((brick) => brick.hp == 1);
    game.bricks.removeWhere((b) => b.hp > 0 && b != last);
    game.balls.add(Ball(last.at(game.clock).center, Offset.zero));
    game.tick(0);
  }

  test('Brick Breaker checkpoints cleared levels and resets only the run', () async {
    final settings = defaults(brickSpec);
    final game = Bricks(settings, prefs);
    expect(game.level, 1);
    clearBrickLevel(game);
    clearBrickLevel(game);
    expect(game.level, 3);
    expect(await game.confirmCheckpoint(), isTrue);
    final fullBoard = game.bricks.length;
    game.bricks.removeLast();
    game.power(0);
    game.balls.add(Ball(const Offset(.1, 1.01), const Offset(0, .8)));
    game.tick(.05);
    expect(game.finished, isTrue);
    game.continueAfterGameOver();
    expect(game.bricks.length, fullBoard - 1);
    expect(game.score, 20);
    await prefs.reload();
    final reopened = Bricks(settings, prefs);
    expect(reopened.level, 3);
    expect(reopened.bricks.length, fullBoard);
    expect(reopened.lives, 1);
    expect(reopened.score, 0);
    expect(reopened.best, 20);
    expect(reopened.wide, 0);
    expect(reopened.balls, isEmpty);
    clearBrickLevel(reopened);
    expect(await reopened.confirmCheckpoint(), isTrue);
    expect(Bricks(settings, prefs).level, 4);
  });

  testWidgets('Brick Breaker shows the saved starting level on setup and exit', (tester) async {
    final game = Bricks(defaults(brickSpec), prefs);
    clearBrickLevel(game);
    await game.confirmCheckpoint();
    await tester.pumpWidget(const MaterialApp(home: ArcadeScreen(brickSpec)));
    await tester.pumpAndSettle();
    expect(find.text('Starting level: 2'), findsOneWidget);
    await tester.ensureVisible(find.text('Play'));
    await tester.tap(find.text('Play'));
    await tester.pump();
    expect(find.text('Level 2'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('starts at level 2'), findsOneWidget);
  });

  test('excluded modes never create or overwrite a round slot', () async {
    for (final spec in [bubbleBlastSpec, gemCrushSpec, snakeSpec]) {
      final g = spec.start(defaults(spec), prefs) as SavedRound;
      expect(g.savesProgress, isFalse);
      await g.saveRound();
      expect(prefs.containsKey(g.saveKey), isFalse);
    }
    expect(
      brickSpec.start(defaults(brickSpec), prefs),
      isNot(isA<SavedRound>()),
    );
  });

  test(
    'Ludo restores teams, a pending die and legal moves, then clears a win',
    () async {
      final save = LudoSave(prefs);
      final game = LudoController.match(
        List.filled(4, PlayerType.human),
        teamMode: true,
      );
      game.players.first.coins.first.pathIndex = 4;
      game.rollDice(autoAdvanceOnNoMove: false);
      await save.write(game);
      final loaded = save.read()!;
      expect(loaded.snapshot(), game.snapshot());
      expect(loaded.validMoveCoinIds, game.validMoveCoinIds);
      expect(loaded.rollDice(), game.diceValue);
      expect(loaded.teams.first.playerIds, ['A', 'C']);
      loaded.status = GameStatus.gameOver;
      await save.write(loaded);
      expect(save.hasMatch, isFalse);
    },
  );

  test(
    'Ludo does not offer a declined release again after reloading',
    () async {
      final match = LudoController.match([
        PlayerType.human,
        PlayerType.bot,
      ], teamMode: false);
      match.answerReleaseOffer(false);
      final save = LudoSave(prefs);
      await save.write(match);
      expect(save.read()!.releaseOfferCount, 0);
    },
  );

  test(
    'gallery copies survive a reload and are removed independently',
    () async {
      const channel = MethodChannel('gamenest/pictures');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final dir = await Directory.systemTemp.createTemp('gamenest_test_');
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'directory');
        return dir.path;
      });
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        await dir.delete();
      });
      final bytes = Uint8List.fromList([4, 9, 2]);
      final game = Sliding({'Mode': 'Medium', 'Tiles': 'Picture'}, prefs);
      game.pictureId = await PuzzlePicture.store(bytes);
      final loaded = await reload(game);
      expect(await PuzzlePicture.load(loaded.pictureId!), bytes);
      await PuzzlePicture.remove(loaded.pictureId!);
      expect(await dir.list().isEmpty, isTrue);
    },
  );

  test(
    'an invalid save clears only that slot and never replaces a different mode',
    () async {
      final game = Solitaire(defaults(solitaireSpec), prefs)..drawFromStock();
      await game.saveRound();
      final other = {'Mode': 'Draw 3'};
      final otherKey = SavedRound.keyFor(game.id, other);
      await prefs.setString(otherKey, '{broken');
      expect(SavedRound.read(prefs, game.id, other), isNull);
      expect(prefs.containsKey(otherKey), isFalse);
      expect(SavedRound.read(prefs, game.id, game.options), isNotNull);
    },
  );

  testWidgets('Ludo setup resumes a human roll with no moves and passes once', (
    tester,
  ) async {
    final match = LudoController.match([
      PlayerType.human,
      PlayerType.human,
    ], teamMode: false);
    await LudoSave(prefs).write(
      LudoController.restore({...match.snapshot(), 'rolled': true, 'die': 2}),
    );
    await tester.pumpWidget(const MaterialApp(home: PlayerSetupScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume match'));
    await tester.pumpAndSettle();
    expect(LudoSave(prefs).read()!.currentPlayerIndex, 1);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your match is saved'), findsOneWidget);
  });

  testWidgets('setup resumes a saved deal and confirms before replacing it', (
    tester,
  ) async {
    final game = Solitaire(defaults(solitaireSpec), prefs)..drawFromStock();
    await game.saveRound();
    await tester.pumpWidget(
      const MaterialApp(home: ArcadeScreen(solitaireSpec)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('New game'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Moves 1'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your game is saved'), findsOneWidget);
  });

  testWidgets('a real move survives leaving and reopening the arcade screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ArcadeScreen(minesSpec),
              ),
            ),
            child: const Text('Mines'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mines'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flag mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('board_mines')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mines'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    final saved = SavedRound.read(prefs, 'mines', defaults(minesSpec))!;
    expect(saved['state']['flags'], [40]);
    expect(saved['state']['flagMode'], isTrue);
  });

  for (final (spec, message) in [
    (brickSpec, 'starts at level 1'),
    (gemCrushSpec, 'round won’t be saved'),
    (bubbleBlastSpec, 'Unlocked levels are saved'),
  ]) {
    testWidgets('${spec.id} explains what survives leaving the default mode', (
      tester,
    ) async {
      await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Play'));
      await tester.tap(find.text('Play'));
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.textContaining(message), findsOneWidget);
    });
  }
}
