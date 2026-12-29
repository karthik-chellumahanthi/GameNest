import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/theme/app_theme.dart';
import 'package:game_nest/games/sudoku/controllers/sudoku_controller.dart';
import 'package:game_nest/games/sudoku/models/sudoku_models.dart';
import 'package:game_nest/games/sudoku/screens/sudoku_screens.dart';
import 'package:game_nest/games/sudoku/widgets/sudoku_widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// A known solution with only the clues needed for each pencil-mark scenario.
SudokuBoard _testBoard({Set<(int, int)> clues = const {}}) {
  final solution = List.generate(
    9,
    (r) => List.generate(9, (c) => (3 * r + r ~/ 3 + c) % 9 + 1),
  );
  return SudokuBoard(
    solution: solution,
    cells: List.generate(
      9,
      (r) => List.generate(
        9,
        (c) => SudokuCell(
          row: r,
          col: c,
          initialValue: clues.contains((r, c)) ? solution[r][c] : 0,
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('marks are tentative in either input order and never cost a heart', () {
    final game = SudokuController()..initGame(difficulty: 'Hard');
    addTearDown(game.dispose);
    game.board = _testBoard(clues: {(8, 8)});
    final cells = game.board.cells.expand((row) => row);
    final clue = cells.firstWhere((cell) => cell.isInitial);
    final cell = cells.firstWhere((cell) => !cell.isInitial);
    final answer = game.board.solution[cell.row][cell.col];
    final wrong = answer % 9 + 1;

    game.toggleMarkMode();
    game.selectNumber(wrong);
    game.selectCell(clue.row, clue.col);
    expect(clue.marks, isEmpty);
    game.selectCell(cell.row, cell.col);
    expect(cell.marks, {wrong});
    expect(cell.userValue, 0);
    expect(game.hearts, 3);
    expect(game.player.totalMistakes, 0);
    expect(game.board.countMistakes(), 0);

    game.selectCell(cell.row, cell.col);
    game.selectNumber(answer);
    expect(cell.marks, {wrong, answer});
    expect(cell.userValue, 0);
    expect(game.selectedCell, same(cell));
    game.selectNumber(answer);
    expect(cell.marks, {wrong});
    game.selectNumber(answer);
    game.clearSelectedCell();
    expect(cell.marks, isEmpty);

    game.toggleMarkMode();
    game.selectNumber(answer);
    expect(cell.userValue, answer);
    game.toggleMarkMode();
    game.setCellValue(cell.row, cell.col, wrong);
    expect(cell.userValue, answer);
    expect(cell.marks, isEmpty);
    expect(game.hearts, 3);
  });

  test(
    'a final mark cannot complete a puzzle and a hint replaces it',
    () async {
      final game = SudokuController()..initGame(difficulty: 'Easy');
      addTearDown(game.dispose);
      final empty = game.board.cells
          .expand((row) => row)
          .where((cell) => !cell.isInitial);
      for (final cell in empty) {
        if (cell == empty.last) game.toggleMarkMode();
        game.setCellValue(
          cell.row,
          cell.col,
          game.board.solution[cell.row][cell.col],
        );
      }
      expect(game.levelComplete, isFalse);
      expect(game.board.isBoardFull(), isFalse);
      game.setCellValue(
        empty.last.row,
        empty.last.col,
        empty.last.marks.single % 9 + 1,
      );
      // The last square has only one legal candidate.
      expect(empty.last.marks, {
        game.board.solution[empty.last.row][empty.last.col],
      });
      game.toggleHintMode();
      game.selectCell(empty.last.row, empty.last.col);
      expect(game.levelComplete, isTrue);
      expect(empty.last.marks, isEmpty);
      expect(await game.loadSavedLevel('Easy'), 2);
      game.nextLevel();
      expect(game.markMode, isFalse);
    },
  );

  test(
    'marks and mode survive resume, reset on restart and support old saves',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final first = SudokuController()..startOrResume(prefs, 'Medium');
      final empty = first.board.cells
          .expand((row) => row)
          .where((c) => !c.isInitial);
      final answer = empty.last;
      final digit = first.board.solution[answer.row][answer.col];
      first.setCellValue(answer.row, answer.col, digit);
      Set<int> candidates(SudokuCell cell) =>
          {1, 2, 3, 4, 5, 6, 7, 8, 9}
            ..removeAll(first.board.peersOf(cell).map((c) => c.userValue));
      final note = empty.firstWhere(
        (c) => c.userValue == 0 && candidates(c).length >= 3,
      );
      final notes = candidates(note).take(3).toSet();
      first.toggleMarkMode();
      for (final digit in notes) {
        first.setCellValue(note.row, note.col, digit);
      }
      first.dispose();

      const key = 'sudoku_v1_medium';
      final saved = jsonDecode(prefs.getString(key)!) as Map<String, dynamic>;
      final resumed = SudokuController()..startOrResume(prefs, 'Medium');
      expect(resumed.markMode, isTrue);
      expect(resumed.board.getCell(note.row, note.col).marks, notes);
      expect(resumed.getCellValue(note.row, note.col), 0);
      expect(resumed.getCellValue(answer.row, answer.col), digit);
      resumed.restartLevel();
      expect(resumed.markMode, isFalse);
      expect(resumed.board.getCell(note.row, note.col).marks, isEmpty);
      resumed.dispose();

      final oldMarks = List.filled(81, 0)..[note.row * 9 + note.col] = 7;
      saved['marks'] = oldMarks.join();
      await prefs.setString(key, jsonEncode(saved));
      final single = SudokuController()..startOrResume(prefs, 'Medium');
      expect(single.board.getCell(note.row, note.col).marks, {7});
      expect(single.getCellValue(answer.row, answer.col), digit);
      single.dispose();

      saved.remove('marks');
      saved.remove('markMode');
      await prefs.setString(key, jsonEncode(saved));
      final legacy = SudokuController()..startOrResume(prefs, 'Medium');
      addTearDown(legacy.dispose);
      expect(legacy.markMode, isFalse);
      expect(legacy.getCellValue(answer.row, answer.col), digit);
      expect(legacy.board.getCell(note.row, note.col).marks, isEmpty);
    },
  );

  for (final hint in [false, true]) {
    test(
      '${hint ? "Hint" : "Correct answer"} removes only matching marks in the 20 related cells',
      () {
        final game = SudokuController()
          ..initGame(difficulty: 'Hard')
          ..board = _testBoard();
        addTearDown(game.dispose);
        final cells = game.board.cells.expand((row) => row);
        final target = game.board.getCell(4, 3);
        expect(game.board.solution[4][3], 8);
        game.toggleMarkMode();
        for (final cell in cells) {
          for (final digit in [1, 7, 8]) {
            game.setCellValue(cell.row, cell.col, digit);
          }
        }
        game.toggleMarkMode();
        game.setCellValue(4, 3, 7);
        expect(game.hearts, 2);
        expect(target.visibleDigit, 7);
        expect(target.showsDigit(8), isFalse);
        for (final cell in cells) {
          expect(cell.marks, {1, 7, 8});
        }
        if (hint) {
          game.clearCell(4, 3);
          expect(target.showsDigit(8), isTrue);
          game.toggleHintMode();
          game.selectCell(4, 3);
        } else {
          game.selectNumber(8);
          game.selectCell(4, 3);
        }
        expect(target.userValue, 8);
        expect(target.marks, isEmpty);
        var cleaned = 0;
        for (final cell in cells) {
          if (cell == target) continue;
          final related =
              cell.row == 4 ||
              cell.col == 3 ||
              (cell.row >= 3 &&
                  cell.row <= 5 &&
                  cell.col >= 3 &&
                  cell.col <= 5);
          expect(
            cell.marks,
            related ? {1, 7} : {1, 7, 8},
            reason: 'at ${cell.row},${cell.col}',
          );
          if (!cell.marks.contains(8)) cleaned++;
        }
        expect(cleaned, 20);
        expect(game.hearts, 2);
      },
    );
  }

  test(
    'erasing a wrong entry after resume recovers its pencil marks',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final game = SudokuController()..startOrResume(prefs, 'Hard');
      final cell = game.board.cells
          .expand((row) => row)
          .firstWhere((c) => !c.isInitial);
      final answer = game.board.solution[cell.row][cell.col];
      game.toggleMarkMode();
      game.setCellValue(cell.row, cell.col, answer);
      game.toggleMarkMode();
      game.setCellValue(cell.row, cell.col, answer % 9 + 1);
      game.dispose();

      final restored = SudokuController()..startOrResume(prefs, 'Hard');
      addTearDown(restored.dispose);
      expect(restored.hearts, 2);
      final saved = restored.board.getCell(cell.row, cell.col);
      expect(saved.showsDigit(answer), isFalse);
      restored.selectCell(cell.row, cell.col);
      restored.clearSelectedCell();
      expect(saved.userValue, 0);
      expect(saved.marks, {answer});
      restored.clearSelectedCell();
      expect(saved.marks, isEmpty);
    },
  );

  testWidgets(
    'the keypad rules out only confirmed row, column and box digits in both modes',
    (tester) async {
      final game = SudokuController()
        ..initGame(difficulty: 'Hard')
        ..stopTimer()
        ..board = _testBoard(clues: {(4, 0), (0, 0)})
        ..setCellValue(1, 4, 8)
        ..toggleHintMode()
        ..selectCell(3, 5)
        ..setCellValue(4, 2, 9)
        ..toggleMarkMode()
        ..setCellValue(4, 1, 6)
        ..toggleMarkMode();
      addTearDown(game.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: game,
          child: const MaterialApp(home: SudokuGameScreenGame()),
        ),
      );
      Finder key(int digit) => find.byKey(ValueKey('sudoku-key-$digit'));
      Finder square(int row, int col) =>
          find.byType(SudokuCellWidget).at(row * 9 + col);
      Set<int> disabled() => {
        for (var n = 1; n <= 10; n++)
          if (!tester.widget<ElevatedButton>(key(n)).enabled) n,
      };
      final grid = tester.getRect(find.byType(SudokuGridWidget));
      final target = game.board.getCell(4, 4);
      expect(disabled(), isEmpty);
      await tester.tap(square(4, 4));
      await tester.pump();
      // Row clue 5, column answer 8 and box hint 7. The note 6, red 9
      // and unrelated clue 1 must all remain available.
      expect(disabled(), {5, 7, 8});
      expect(
        find.descendant(of: key(5), matching: find.text('8')),
        findsOneWidget,
      );
      await tester.tap(key(5));
      await tester.pump();
      expect(target.userValue, 0);
      expect(game.hearts, 2);
      await tester.tap(find.text('Mark'));
      await tester.pump();
      expect(disabled(), {5, 7, 8});
      await tester.tap(key(7));
      await tester.pump();
      expect(game.hasMarkConflict(game.board.getCell(3, 5)), isTrue);
      expect(target.marks, isEmpty);
      await tester.pump(const Duration(milliseconds: 400));
      expect(game.hasMarkConflict(game.board.getCell(3, 5)), isFalse);
      for (final digit in [6, 9]) {
        await tester.tap(key(digit));
        await tester.pump();
      }
      expect(target.marks, {6, 9});
      expect(disabled(), {5, 7, 8});
      await tester.tap(find.text('Mark'));
      await tester.pump();
      await tester.tap(square(0, 2));
      await tester.pump();
      expect(disabled(), {1});
      await tester.tap(square(0, 2));
      await tester.pump();
      expect(disabled(), isEmpty);

      // Number-first input cannot bypass the keypad restriction.
      await tester.tap(key(8));
      await tester.pump();
      await tester.tap(square(4, 4));
      await tester.pump();
      expect(disabled(), {5, 7, 8});
      expect(target.userValue, 0);
      expect(target.marks, {6, 9});
      expect(game.hearts, 2);
      await tester.tap(key(9));
      await tester.pumpAndSettle();
      expect(target.userValue, 9);
      expect(disabled(), isEmpty);
      expect(tester.getRect(find.byType(SudokuGridWidget)), grid);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'blocked marks flash only conflicting numbers for 400 ms in either input order',
    (tester) async {
      final game = SudokuController()
        ..initGame(difficulty: 'Easy')
        ..stopTimer()
        ..board = _testBoard(clues: {(4, 3), (2, 1)})
        ..setCellValue(7, 2, 8)
        ..setCellValue(5, 0, 8)
        ..toggleMarkMode();
      addTearDown(game.dispose);
      final target = game.board.getCell(4, 2);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: game,
          child: const MaterialApp(
            home: Center(
              child: SizedBox.square(dimension: 360, child: SudokuGridWidget()),
            ),
          ),
        ),
      );
      final squares = find.byType(SudokuCellWidget);
      final square = squares.at(4 * 9 + 2);
      final bounds = tester.getRect(square);
      Set<int> redCells() {
        final tiles = tester.widgetList<Container>(
          find.descendant(of: squares, matching: find.byType(Container)),
        );
        return {
          for (final (index, tile) in tiles.indexed)
            if ((tile.decoration! as BoxDecoration).color ==
                const Color(0xFFFFCDD2))
              index,
        };
      }

      // The 8 at (2, 1) is outside the target's row, column and box.
      const conflicts = {4 * 9 + 3, 7 * 9 + 2, 5 * 9};
      game.selectNumber(8);
      await tester.tap(square);
      await tester.pump();
      expect(redCells(), conflicts);
      expect(target.marks, isEmpty);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(square);
      game.selectNumber(8);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 399));
      expect(redCells(), conflicts);
      expect(target.marks, isEmpty);
      expect(game.hearts, 3);
      expect(game.player.totalMistakes, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(redCells(), isEmpty);
      expect(game.selectedCell, same(target));
      expect(tester.getRect(square), bounds);
      game.selectNumber(7);
      expect(target.marks, {7});
      game.selectNumber(8);
      expect(target.marks, {7});
      game.restartLevel();
      game.stopTimer();
      await tester.pump();
      expect(redCells(), isEmpty);
    },
  );

  for (final size in [const Size(320, 568), const Size(390, 844)]) {
    testWidgets(
      'Mark stays between Hint and Restart without moving content at $size',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final game = SudokuController()
          ..initGame(difficulty: 'Easy')
          ..stopTimer()
          ..board = _testBoard();
        addTearDown(game.dispose);
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: game,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SudokuGameScreenGame(),
            ),
          ),
        );
        final square = find
            .byWidgetPredicate(
              (w) => w is SudokuCellWidget && w.initialValue == 0,
            )
            .first;
        final cell = tester.widget<SudokuCellWidget>(square);
        final answer = game.board.solution[cell.row][cell.col];
        final pad = find.byType(SudokuNumberPad);
        Finder digit(int n) => find.byKey(ValueKey('sudoku-key-$n'));
        Rect button(String label) => tester.getRect(
          find.ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is ElevatedButton),
          ),
        );
        List<Rect> layout() => [
          tester.getRect(find.byType(SudokuGridWidget)),
          tester.getRect(pad),
          tester.getRect(digit(1)),
          button('Hint'),
          button('Mark'),
          button('Restart'),
          tester.getRect(square),
        ];
        final before = layout();
        for (var n = 1; n <= 9; n++) {
          final key = tester.widget<ElevatedButton>(digit(n));
          expect(
            key.style!.backgroundColor!.resolve({}),
            const Color(0xFFB9E5FF),
          );
          expect(
            key.style!.foregroundColor!.resolve({}),
            const Color(0xFF073965),
          );
        }
        expect(button('Hint').right, lessThan(button('Mark').left));
        expect(button('Mark').right, lessThan(button('Restart').left));
        expect(button('Mark').top, button('Hint').top);
        expect(button('Mark').height, button('Restart').height);
        expect(button('Mark').bottom, lessThan(size.height - 116));
        expect(find.byType(Scrollable), findsNothing);

        await tester.tap(find.text('Mark'));
        await tester.pumpAndSettle();
        expect(game.markMode, isTrue);
        expect(layout(), before);
        await tester.tap(square);
        await tester.pump();
        for (final n in [9, 1, 5, 2, 7, 4, 6, 8, 3]) {
          await tester.tap(digit(n));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        final text = find.descendant(
          of: square,
          matching: find.text('$answer'),
        );
        final note = tester.getRect(text);
        final box = tester.getRect(square);
        expect(box, before.last);
        for (var n = 1; n <= 9; n++) {
          final pencil = find.descendant(of: square, matching: find.text('$n'));
          final center = tester.getCenter(pencil);
          final position =
              box.topLeft +
              Offset(
                ((n - 1) % 3 + .5) * box.width / 3,
                ((n - 1) ~/ 3 + .5) * box.height / 3,
              );
          expect(
            (center - position).distance,
            lessThan(0.1),
            reason: 'Mark $n',
          );
          expect(
            tester.widget<Text>(pencil).style!.color,
            const Color(0xFF1055B5),
          );
          expect(tester.widget<Text>(pencil).style!.fontSize, 14);
          expect(
            tester.widget<Text>(pencil).style!.fontWeight,
            FontWeight.w600,
          );
        }
        await tester.tap(digit(5));
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: square, matching: find.text('5')),
          findsNothing,
        );
        expect(
          tester
              .getCenter(find.descendant(of: square, matching: find.text('9')))
              .dx,
          closeTo(box.left + 5 * box.width / 6, 0.1),
        );
        expect(layout(), before);

        game.toggleHintMode();
        await tester.pumpAndSettle();
        expect(button('Cancel hint'), before[3]);
        expect(button('Mark'), before[4]);
        expect(button('Restart'), before[5]);
        await tester.tap(find.text('Cancel hint'));
        await tester.pumpAndSettle();
        expect(game.markMode, isTrue);
        await tester.tap(find.text('Mark'));
        await tester.pumpAndSettle();
        expect(game.markMode, isFalse);
        expect(layout(), before);
        await tester.tap(digit(answer));
        await tester.pump();
        await tester.tap(square);
        await tester.pumpAndSettle();
        expect(game.board.getCell(cell.row, cell.col).marks, isEmpty);
        expect(game.getCellValue(cell.row, cell.col), answer);
        expect(tester.widget<Text>(text).style!.color, const Color(0xFF1055B5));
        expect(tester.widget<Text>(text).style!.fontWeight, FontWeight.normal);
        expect(tester.getRect(text).height, closeTo(box.height * .82, .1));
        expect((tester.getCenter(text) - box.center).distance, lessThan(.1));
        expect(tester.getRect(text).height, greaterThan(note.height));
        expect(layout(), before);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
