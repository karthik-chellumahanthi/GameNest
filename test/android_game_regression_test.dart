import 'reward_test_setup.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:game_nest/core/utils/constants.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/emoji_pop/game_engine.dart';
import 'package:game_nest/games/emoji_pop/models.dart';
import 'package:game_nest/games/memory/controllers/memory_controller.dart';
import 'package:game_nest/games/memory/widgets/memory_card_widget.dart';
import 'package:game_nest/games/number_merge/number_merge.dart';
import 'package:game_nest/games/sudoku/controllers/sudoku_controller.dart';
import 'package:game_nest/games/sudoku/data/sudoku_level_data.dart';
import 'package:game_nest/games/sudoku/widgets/sudoku_widgets.dart';
import 'package:game_nest/games/tictactoe/controllers/tictactoe_controller.dart';
import 'package:game_nest/games/tictactoe/models/tictactoe_models.dart';
import 'package:game_nest/games/tictactoe/widgets/tictactoe_widgets.dart';
import 'package:game_nest/models/game_model.dart';
import 'package:game_nest/screens/home_screen.dart';
import 'package:game_nest/main.dart';

/// Independent bit-mask solver. Stops as soon as it finds a second completion.
int countSolutions(List<List<int>> grid) {
  final cells = grid.expand((row) => row).toList();
  final rows = List.filled(9, 0),
      cols = List.filled(9, 0),
      boxes = List.filled(9, 0);
  void mark(int i, int bit) {
    rows[i ~/ 9] ^= bit;
    cols[i % 9] ^= bit;
    boxes[(i ~/ 27) * 3 + (i % 9 ~/ 3)] ^= bit;
  }

  for (var i = 0; i < 81; i++) {
    if (cells[i] != 0) mark(i, 1 << cells[i]);
  }
  int solve() {
    var cell = -1, size = 10, candidates = 0;
    for (var i = 0; i < 81; i++) {
      if (cells[i] != 0) continue;
      final mask =
          0x3fe &
          ~(rows[i ~/ 9] | cols[i % 9] | boxes[i ~/ 27 * 3 + i % 9 ~/ 3]);
      var count = 0;
      for (var bits = mask; bits != 0; bits &= bits - 1) {
        count++;
      }
      if (count == 0) return 0;
      if (count < size) {
        cell = i;
        size = count;
        candidates = mask;
      }
    }
    if (cell == -1) return 1;
    var total = 0;
    cells[cell] = -1;
    while (candidates != 0 && total < 2) {
      final bit = candidates & -candidates;
      candidates ^= bit;
      mark(cell, bit);
      total += solve();
      mark(cell, bit);
    }
    cells[cell] = 0;
    return total;
  }

  return solve();
}

void main() {
  configureRewardTests();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'all 400 Sudoku puzzles have the advertised clues and exactly one answer',
    () {
      final puzzles = <String>{};
      for (final (difficulty, blanks) in [
        ('Easy', equals(35)),
        ('Medium', equals(45)),
        ('Hard', equals(55)),
        ('Extreme', inInclusiveRange(57, 59)),
      ]) {
        for (var n = 1; n <= 100; n++) {
          final level = SudokuLevelData.getLevel(difficulty, n);
          expect((level.difficulty, level.levelNumber), (difficulty, n));
          final values = level.puzzle.expand((row) => row);
          expect(puzzles.add(values.join()), isTrue);
          expect(
            values.where((v) => v == 0).length,
            blanks,
            reason: '$difficulty $n',
          );
          for (var r = 0; r < 9; r++) {
            final units = [
              level.solution[r],
              [for (var c = 0; c < 9; c++) level.solution[c][r]],
              [
                for (var c = 0; c < 9; c++)
                  level.solution[r ~/ 3 * 3 + c ~/ 3][r % 3 * 3 + c % 3],
              ],
            ];
            for (final unit in units) {
              expect(unit, unorderedEquals([1, 2, 3, 4, 5, 6, 7, 8, 9]));
            }
            for (var c = 0; c < 9; c++) {
              if (level.puzzle[r][c] != 0) {
                expect(level.puzzle[r][c], level.solution[r][c]);
              }
            }
          }
          expect(countSolutions(level.puzzle), 1, reason: '$difficulty $n');
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'Sudoku Retry, Next and final hint preserve level and difficulty',
    () async {
      final controller = SudokuController()
        ..initGame(difficulty: 'Medium', startLevel: 99);
      addTearDown(controller.dispose);
      void solve({bool hint = false}) {
        final empty = controller.board.cells
            .expand((row) => row)
            .where((cell) => !cell.isInitial)
            .toList();
        for (final cell in empty) {
          if (hint && cell == empty.last) {
            controller.toggleHintMode();
            controller.selectCell(cell.row, cell.col);
          } else {
            controller.setCellValue(
              cell.row,
              cell.col,
              controller.board.solution[cell.row][cell.col],
            );
          }
        }
      }

      solve();
      expect(controller.levelComplete, true);
      expect(controller.getCurrentLevel(), 99);
      expect(await controller.loadSavedLevel('Medium'), 100);
      expect(await controller.loadSavedLevel('Hard'), 1);
      controller.restartLevel();
      expect(controller.getCurrentLevel(), 99);
      expect(controller.levelComplete, false);
      solve(hint: true);
      controller.nextLevel();
      controller.nextLevel();
      expect(controller.getCurrentLevel(), 100);
      expect(controller.levelComplete, false);
      solve(hint: true);
      controller.nextLevel();
      expect(controller.levelComplete, true);
      expect(await controller.loadSavedLevel('Medium'), 100);
    },
  );

  for (final game in ['memory', 'tictactoe']) {
    testWidgets('$game restarts from its header only after confirmation', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const GameNestApp());
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.pushNamed(
        '/$game',
        arguments: const GameModeModel(mode: GameMode.friendMode),
      );
      await tester.pumpAndSettle();

      final memory = game == 'memory';
      final firstCell = find
          .byType(memory ? MemoryCardWidget : TicTacToeCellWidget)
          .first;
      bool hasPlayed() => memory
          ? tester.widget<MemoryCardWidget>(firstCell).card.isFlipped
          : tester.widget<TicTacToeCellWidget>(firstCell).state !=
                CellState.empty;
      final restart = find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('Restart'),
      );

      expect(find.text('Home'), findsNothing);
      final board = find.byType(GridView).last;
      expect(tester.getBottomLeft(board).dy, lessThanOrEqualTo(740 - 64));
      await tester.tap(firstCell);
      await tester.pumpAndSettle();
      expect(hasPlayed(), isTrue);
      await tester.tap(restart);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(hasPlayed(), isTrue);
      await tester.tap(restart);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Restart'));
      await tester.pumpAndSettle();
      expect(hasPlayed(), isFalse);
    });
  }

  testWidgets('Memory discards stale flips and accepts only human turns', (
    tester,
  ) async {
    final g = MemoryController()
      ..initGame(
        player1Name: 'A',
        player2Name: 'Bot',
        isPlayer2Bot: true,
        botDifficulty: 1,
      );
    int mismatch() =>
        g.cards.indexWhere((card) => card.emoji != g.cards.first.emoji);
    g.flipCard(0);
    g.flipCard(mismatch());
    g.restartGame();
    await tester.pump(const Duration(seconds: 4));
    expect(g.cards.every((card) => !card.isFlipped), true);
    expect(g.matchedPairs, 0);
    g.flipCard(0);
    g.flipCard(mismatch());
    await tester.pump(AppConstants.cardFlipDuration);
    await tester.pump(AppConstants.cardHideDuration);
    expect(g.humanTurn, false);
    await g.flipCard(0);
    expect(g.firstFlippedIndex, isNull);
    g.delay.pause();
    await tester.pump(const Duration(seconds: 10));
    expect(g.firstFlippedIndex, isNull);
    g.delay.resume();
    await tester.pump(const Duration(milliseconds: 510));
    await tester.pump(const Duration(milliseconds: 310));
    expect(g.firstFlippedIndex, isNotNull);
    g.restartGame();
    await tester.pump(const Duration(seconds: 2));
    expect(g.firstFlippedIndex, isNull);
    g.flipCard(0);
    g.flipCard(mismatch());
    g.dispose();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('TicTacToe rejects fast taps and cancels stale bot replies', (
    tester,
  ) async {
    final g = TicTacToeController()
      ..initGame(withBot: true, botDiff: BotDifficulty.easy);
    g.playMove(0);
    g.playMove(1);
    expect(g.board.getEmptyCells().length, 8);
    g.restartGame();
    await tester.pump(const Duration(seconds: 1));
    expect(g.board.getEmptyCells().length, 9);
    g.playMove(0);
    g.newSeries(withBot: true, botDiff: BotDifficulty.medium);
    await tester.pump(const Duration(seconds: 1));
    expect(g.board.getEmptyCells().length, 9);
    g.playMove(3);
    g.delay.pause();
    await tester.pump(const Duration(seconds: 5));
    expect(g.board.getEmptyCells().length, 8);
    g.delay.resume();
    await tester.pump(const Duration(seconds: 1));
    expect(g.board.getEmptyCells().length, 7);
    g.playMove(g.board.getEmptyCells().first);
    g.dispose();
    await tester.pump(const Duration(seconds: 1));
  });

  test(
    '2048 repairs just the damaged mode and keeps valid boards and records',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final easy = NumberMerge({'Mode': 'Easy'}, prefs);
      final classic = NumberMerge({'Mode': 'Classic'}, prefs);
      final untouched = prefs.getString(easy.saveKey);
      await prefs.setInt(classic.recordKey, 512);
      final valid = [2, 4, ...List.filled(14, 0)];
      final data = {'board': valid, 'score': 8, 'continued': false};
      for (final payload in [
        '{',
        '[]',
        jsonEncode({
          ...data,
          'board': [2, 4],
        }),
        jsonEncode({...data, 'score': '8'}),
        jsonEncode({
          ...data,
          'board': [3, ...valid.skip(1)],
        }),
        jsonEncode({...data, 'continued': 0}),
        jsonEncode({...data, 'board': List.filled(16, 0)}),
      ]) {
        await prefs.setString(classic.saveKey, payload);
        final restored = NumberMerge(classic.options, prefs);
        expect(restored.board.where((v) => v > 0).length, 2);
        expect(restored.score, 0);
        expect(restored.best, 512);
        expect(prefs.getString(easy.saveKey), untouched);
      }
      await prefs.setInt(classic.saveKey, 100);
      expect(NumberMerge(classic.options, prefs).score, 0);
      await prefs.setString(
        classic.saveKey,
        jsonEncode({
          ...data,
          'undo': [1],
          'oldScore': 1,
          'oldContinued': false,
        }),
      );
      final g = NumberMerge(classic.options, prefs);
      expect(g.board, valid);
      expect(g.score, 8);
      expect(g.undoState, isNull);
      expect(jsonDecode(prefs.getString(classic.saveKey)!)['undo'], isNull);
    },
  );

  testWidgets('Emoji Pop power-ups use active play time', (tester) async {
    final g = EmojiPopGame(screenWidth: 400, screenHeight: 800)..startGame();
    g.powerUpState.activate(EmojiType.ice);
    g.update(1);
    g.pauseGame();
    final remaining = g.powerUpState.getTimeRemaining();
    await tester.pump(const Duration(seconds: 8));
    g.update(10);
    expect(g.powerUpState.getTimeRemaining(), remaining);
    g.pauseGame();
    g.update(remaining);
    expect(g.powerUpState.isActive, false);
    g.dispose();
  });

  testWidgets(
    'home search filters, clears and adapts from narrow phone to tablet',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const GameNestApp());
      int columns() =>
          (tester.widget<GridView>(find.byType(GridView)).gridDelegate
                  as SliverGridDelegateWithFixedCrossAxisCount)
              .crossAxisCount;
      expect(columns(), 2);
      await tester.tap(find.byTooltip('Search games'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), ' JACK ');
      await tester.pump();
      expect(find.text('No matching games'), findsOneWidget);
      await tester.enterText(find.byType(TextField), ' FrUiT ');
      await tester.pump();
      expect(find.text('Fruit Merge'), findsOneWidget);
      expect(find.text('Memory Game'), findsNothing);
      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      expect(find.text('Memory Game'), findsOneWidget);
      tester.view.physicalSize = const Size(840, 900);
      await tester.pump();
      expect(columns(), 4);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Sudoku immediately opens, pauses through Android background and exits once',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 680);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const GameNestApp());
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.pushNamed('/sudoku');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Easy'));
      await tester.pump();
      expect(find.text('Level 1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:01'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 6));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('00:01'), findsOneWidget);
      await tester.tap(find.text('Resume'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:02'), findsOneWidget);
      await nav.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Exit Game?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resume'));
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exit'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Sudoku unlocks a hint only after Watch ad is tapped', (
    tester,
  ) async {
    await tester.pumpWidget(const GameNestApp());
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.pushNamed('/sudoku');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Easy'));
    await tester.pumpAndSettle();
    final initialGrid = tester.getRect(find.byType(SudokuGridWidget));

    await tester.tap(find.text('Hint'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel hint'), findsNothing);

    await tester.tap(find.text('Hint'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watch ad'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel hint'), findsOneWidget);
    expect(tester.getRect(find.byType(SudokuGridWidget)), initialGrid);
    expect(
      find.text('Select an empty cell to reveal the answer'),
      findsOneWidget,
    );
    final cancelHint = find.text('Cancel hint');
    await tester.ensureVisible(cancelHint);
    await tester.pumpAndSettle();
    await tester.tap(cancelHint);
    await tester.pump();
    expect(find.text('Watch ad'), findsNothing);
    expect(cancelHint, findsNothing);
    expect(tester.getRect(find.byType(SudokuGridWidget)), initialGrid);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('idle 2048 board does not schedule frames', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ArcadeScreen(numberSpec)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
  });
}
