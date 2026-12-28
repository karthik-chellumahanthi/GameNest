import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/theme/app_theme.dart';
import 'package:game_nest/games/sudoku/controllers/sudoku_controller.dart';
import 'package:game_nest/games/sudoku/screens/sudoku_screens.dart';
import 'package:game_nest/games/sudoku/widgets/sudoku_widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('marks are tentative in either input order and never cost a heart', () {
    final game = SudokuController()..initGame(difficulty: 'Hard');
    addTearDown(game.dispose);
    final cells = game.board.cells.expand((row) => row);
    final clue = cells.firstWhere((cell) => cell.isInitial);
    final cell = cells.firstWhere((cell) => !cell.isInitial);
    final answer = game.board.solution[cell.row][cell.col];
    final wrong = answer % 9 + 1;

    game.toggleMarkMode();
    game.selectNumber(wrong);
    game.selectCell(clue.row, clue.col);
    expect(clue.mark, 0);
    game.selectCell(cell.row, cell.col);
    expect(cell.mark, wrong);
    expect(cell.userValue, 0);
    expect(game.hearts, 3);
    expect(game.player.totalMistakes, 0);
    expect(game.board.countMistakes(), 0);

    game.selectCell(cell.row, cell.col);
    game.selectNumber(answer);
    expect(cell.mark, answer);
    expect(cell.userValue, 0);
    game.selectCell(cell.row, cell.col);
    game.selectNumber(answer);
    expect(cell.mark, 0);
    game.setCellValue(cell.row, cell.col, wrong);
    game.selectCell(cell.row, cell.col);
    game.clearSelectedCell();
    expect(cell.mark, 0);

    game.toggleMarkMode();
    game.selectNumber(answer);
    expect(cell.userValue, answer);
    game.toggleMarkMode();
    game.setCellValue(cell.row, cell.col, wrong);
    expect(cell.userValue, answer);
    expect(cell.mark, 0);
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
      expect(empty.last.mark, isNonZero);
      game.toggleHintMode();
      game.selectCell(empty.last.row, empty.last.col);
      expect(game.levelComplete, isTrue);
      expect(empty.last.mark, 0);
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
      final note = empty.first;
      final answer = empty.last;
      final digit = first.board.solution[answer.row][answer.col];
      first.setCellValue(answer.row, answer.col, digit);
      first.toggleMarkMode();
      first.setCellValue(note.row, note.col, 7);
      first.dispose();

      const key = 'sudoku_v1_medium';
      final saved = jsonDecode(prefs.getString(key)!) as Map<String, dynamic>;
      final resumed = SudokuController()..startOrResume(prefs, 'Medium');
      expect(resumed.markMode, isTrue);
      expect(resumed.board.getCell(note.row, note.col).mark, 7);
      expect(resumed.getCellValue(note.row, note.col), 0);
      expect(resumed.getCellValue(answer.row, answer.col), digit);
      resumed.restartLevel();
      expect(resumed.markMode, isFalse);
      expect(resumed.board.getCell(note.row, note.col).mark, 0);
      resumed.dispose();

      saved.remove('marks');
      saved.remove('markMode');
      await prefs.setString(key, jsonEncode(saved));
      final legacy = SudokuController()..startOrResume(prefs, 'Medium');
      addTearDown(legacy.dispose);
      expect(legacy.markMode, isFalse);
      expect(legacy.getCellValue(answer.row, answer.col), digit);
      expect(legacy.board.getCell(note.row, note.col).mark, 0);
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
          ..stopTimer();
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
        Finder digit(int n) =>
            find.descendant(of: pad, matching: find.text('$n'));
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
        await tester.tap(digit(answer));
        await tester.pumpAndSettle();
        final text = find.descendant(
          of: square,
          matching: find.text('$answer'),
        );
        final note = tester.getRect(text);
        final box = tester.getRect(square);
        expect(box, before.last);
        expect(note.center.dx, greaterThan(box.center.dx));
        expect(note.center.dy, lessThan(box.center.dy));
        expect(box.contains(note.center), isTrue);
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
        expect(game.board.getCell(cell.row, cell.col).mark, 0);
        expect(game.getCellValue(cell.row, cell.col), answer);
        expect(tester.getRect(text).height, greaterThan(note.height));
        expect(layout(), before);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
