import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/theme/app_theme.dart';
import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:game_nest/games/sudoku/controllers/sudoku_controller.dart';
import 'package:game_nest/games/sudoku/data/extreme_puzzles.dart';
import 'package:game_nest/games/sudoku/data/sudoku_level_data.dart';
import 'package:game_nest/games/sudoku/screens/sudoku_screens.dart';
import 'package:game_nest/games/sudoku/widgets/sudoku_widgets.dart';
import 'package:game_nest/services/ad_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tool/sudoku_grader.dart';
import 'reward_test_setup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  configureRewardTests();

  test('Extreme needs advanced logic from level 1 through level 100', () {
    expect(extremePuzzles, hasLength(100));
    final techniques = <Technique>{};
    final solutions = <String>{};
    final layouts = <String>{};
    var previous = 0;
    for (var n = 1; n <= 100; n++) {
      final level = SudokuLevelData.getLevel('Extreme', n);
      final puzzle = level.puzzle.expand((row) => row).toList();
      final reason = 'Extreme $n';
      expect(
        layouts.add(puzzle.map((v) => v == 0 ? 0 : 1).join()),
        isTrue,
        reason: reason,
      );
      expect(
        gradeSudoku(puzzle, advanced: false).solution,
        isNull,
        reason: reason,
      );
      final grade = gradeSudoku(puzzle);
      final expected = level.solution.expand((row) => row).join();
      expect(grade.solution, expected, reason: reason);
      expect(solutions.add(expected), isTrue, reason: reason);
      final minimum = 2 + 2 * ((n - 1) ~/ 25);
      expect(grade.steps.length, greaterThanOrEqualTo(minimum), reason: reason);
      expect(
        grade.steps.length,
        greaterThanOrEqualTo(previous),
        reason: reason,
      );
      previous = grade.steps.length;
      techniques.addAll(grade.steps);
    }
    expect(techniques, containsAll(Technique.values));
  });

  test(
    'Extreme preserves the round and unlocks levels independently of Hard',
    () async {
      SharedPreferences.setMockInitialValues({
        'sudoku_current_level_hard': 42,
        'sudoku_current_level_extreme': 99,
      });
      final prefs = await SharedPreferences.getInstance();
      final hard = SudokuController()..startOrResume(prefs, 'Hard');
      hard.dispose();
      final hardSave = prefs.getString('sudoku_v1_hard');
      final first = SudokuController()..startOrResume(prefs, 'Extreme');
      expect(first.getCurrentLevel(), 99);
      expect(first.hearts, 3);
      final empty = first.board.cells
          .expand((row) => row)
          .where((c) => !c.isInitial);
      final note = empty.first, wrong = empty.last;
      first.elapsedSeconds = 193;
      first.toggleMarkMode();
      final candidate = first.board.solution[note.row][note.col];
      first.setCellValue(note.row, note.col, candidate);
      first.toggleMarkMode();
      final mistake = first.board.solution[wrong.row][wrong.col] % 9 + 1;
      for (var i = 0; i < 3; i++) {
        first.setCellValue(wrong.row, wrong.col, mistake);
      }
      expect(first.canContinueAfterGameOver, isTrue);
      first.continueAfterGameOver();
      first.dispose();

      final game = SudokuController()..startOrResume(prefs, 'Extreme');
      addTearDown(game.dispose);
      expect(game.getCurrentLevel(), 99);
      expect(game.hearts, 1);
      expect(game.elapsedSeconds, 193);
      expect(game.board.getCell(note.row, note.col).marks, {candidate});
      expect(game.getCellValue(wrong.row, wrong.col), mistake);
      game.setCellValue(wrong.row, wrong.col, mistake);
      expect(game.gameOver, isTrue);
      expect(game.canContinueAfterGameOver, isFalse);
      game.restartLevel();
      expect(game.getCurrentLevel(), 99);
      expect(game.hearts, 3);
      expect(game.elapsedSeconds, 0);
      expect(game.board.getCell(note.row, note.col).marks, isEmpty);

      for (final level in [99, 100]) {
        expect(game.getCurrentLevel(), level);
        expect(game.getDifficulty(), 'Extreme');
        for (final cell in game.board.cells.expand((row) => row)) {
          if (!cell.isInitial) {
            game.setCellValue(
              cell.row,
              cell.col,
              game.board.solution[cell.row][cell.col],
            );
          }
        }
        expect(game.levelComplete, isTrue);
        expect(await game.loadSavedLevel('Extreme'), 100);
        expect(SudokuController.savedRoundLevel(prefs, 'Extreme'), isNull);
        game.nextLevel();
      }
      expect(game.levelComplete, isTrue);
      expect(game.getCurrentLevel(), 100);
      expect(await game.loadSavedLevel('Hard'), 42);
      expect(prefs.getString('sudoku_v1_hard'), hardSave);
    },
  );

  for (final (size, scale) in [
    (const Size(320, 480), 1.0),
    (const Size(320, 568), 1.6),
    (const Size(390, 844), 1.0),
    (const Size(800, 1280), 1.0),
    (const Size(568, 320), 1.3),
  ]) {
    testWidgets('All Sudoku difficulties fit without scrolling at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => SudokuController(),
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const SudokuDifficultyScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Scrollable), findsNothing);
      expect(find.text('Select Difficulty').hitTestable(), findsOneWidget);
      final cards = <Rect>[];
      for (final label in ['Easy', 'Medium', 'Hard', 'Extreme']) {
        final text = find.text(label);
        expect(text.hitTestable(), findsOneWidget);
        final button = find.ancestor(
          of: text,
          matching: find.byType(GestureDetector),
        ).first;
        final rect = tester.getRect(button);
        expect(
          rect.top,
          greaterThan(tester.getBottomLeft(find.byType(AppBar)).dy),
        );
        expect(rect.bottom, lessThanOrEqualTo(size.height - 48));
        expect(rect.height, inInclusiveRange(48, 116.01));
        expect(rect.width, lessThanOrEqualTo(250));
        expect(cards.any(rect.overlaps), isFalse);
        cards.add(rect);
      }
      expect(cards[0].top == cards[1].top, size.width > size.height);
      final before = tester.getCenter(find.text('Extreme'));
      await tester.drag(find.text('Medium'), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.text('Extreme')), before);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(320, 568), const Size(412, 915)]) {
    testWidgets('Extreme setup, board, hints and resume at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      addTearDown(AdService.instance.resetForTest);
      Future<SudokuController> open() async {
        final game = SudokuController();
        addTearDown(game.dispose);
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: game,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SudokuDifficultyScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return game;
      }

      final game = await open();
      expect(
        find.text('57–59 empty cells\nAdvanced logic puzzles'),
        findsOneWidget,
      );
      final extreme = find.text('Extreme');
      expect(
        tester.getTopLeft(extreme).dy,
        greaterThan(tester.getBottomLeft(find.text('Hard')).dy),
      );
      expect(extreme.hitTestable(), findsOneWidget);
      await tester.tap(extreme);
      await tester.pumpAndSettle();
      expect(game.getDifficulty(), 'Extreme');
      expect(game.getCurrentLevel(), 1);
      expect(find.byType(Scrollable), findsNothing);
      expect(find.byType(SudokuCellWidget), findsNWidgets(81));
      final banner = find.byType(GameplayBannerSpace);
      final pad = find.byType(SudokuNumberPad);
      expect(tester.getSize(banner).height, 116);
      expect(
        tester.getBottomLeft(pad).dy,
        lessThanOrEqualTo(size.height - 116 + .01),
      );

      final blank = find
          .byWidgetPredicate(
            (w) => w is SudokuCellWidget && w.initialValue == 0,
          )
          .first;
      final cell = tester.widget<SudokuCellWidget>(blank);
      await tester.tap(find.text('Hint'));
      await tester.pumpAndSettle();
      expect(find.text('Spend 5 coins ('), findsOneWidget);
      await tester.tap(find.text('Watch ad'));
      await tester.pumpAndSettle();
      expect(game.hintMode, isTrue);
      await tester.tap(blank);
      await tester.pumpAndSettle();
      final digit = game.board.solution[cell.row][cell.col];
      expect(game.getCellValue(cell.row, cell.col), digit);
      expect(game.hintMode, isFalse);
      await tester.tap(blank);
      await tester.pump();
      expect(tester.widget<SudokuCellWidget>(blank).isSelected, isTrue);
      expect(
        tester
            .widgetList<SudokuCellWidget>(find.byType(SudokuCellWidget))
            .where((c) => c.inSelectedLine),
        hasLength(17),
      );

      AdService.instance.setBannersEnabled(false);
      await tester.pumpAndSettle();
      expect(tester.getSize(banner).height, 0);
      expect(find.byType(Scrollable), findsNothing);
      expect(
        tester.getBottomLeft(pad).dy,
        lessThanOrEqualTo(size.height + .01),
      );
      game.pause();
      await tester.pumpWidget(const SizedBox());
      final resumed = await open();
      expect(find.text('Resume level 1'), findsOneWidget);
      await tester.tap(extreme);
      await tester.pumpAndSettle();
      expect(resumed.getCellValue(cell.row, cell.col), digit);
      expect(tester.takeException(), isNull);
      resumed.pause();
      await tester.pumpWidget(const SizedBox());
    });
  }
}
