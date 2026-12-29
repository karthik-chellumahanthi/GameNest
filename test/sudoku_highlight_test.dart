import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/sudoku/controllers/sudoku_controller.dart';
import 'package:game_nest/games/sudoku/models/sudoku_models.dart';
import 'package:game_nest/games/sudoku/widgets/sudoku_widgets.dart';
import 'package:provider/provider.dart';

void main() {
  late SudokuController game;
  late List<SudokuCell> cells;

  setUp(() {
    game = SudokuController()
      ..initGame(difficulty: 'Easy')
      ..stopTimer();
    cells = game.board.cells.expand((row) => row).toList();
  });
  tearDown(() => game.dispose());

  testWidgets(
    'tapping a clue, entry, mark or blank highlights only visible digits and the two lines',
    (tester) async {
      final clue = cells.firstWhere(
        (c) =>
            c.isInitial &&
            cells.where((other) => other.userValue == c.userValue).length > 1 &&
            game.board.cells[c.row].any((other) => !other.isInitial),
      );
      final wrong = game.board.cells[clue.row].firstWhere((c) => !c.isInitial);
      final mark = cells.lastWhere(
        (c) => !c.isInitial && c.row != clue.row && c.col != clue.col,
      );
      final blank = cells.firstWhere(
        (c) => c.userValue == 0 && c != wrong && c != mark,
      );
      game.setCellValue(wrong.row, wrong.col, clue.userValue);
      // Use a pre-existing mark to test highlighting independently of entry rules.
      mark.setMarks([clue.userValue]);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: game,
          child: const MaterialApp(
            home: Center(
              child: SizedBox.square(dimension: 350, child: SudokuGridWidget()),
            ),
          ),
        ),
      );

      final grid = find.byType(SudokuGridWidget);
      final squares = find.byType(SudokuCellWidget);
      Finder square(SudokuCell cell) => squares.at(cell.row * 9 + cell.col);
      List<Color> colors() => [
        for (final box in tester.widgetList<Container>(
          find.descendant(of: squares, matching: find.byType(Container)),
        ))
          (box.decoration! as BoxDecoration).color!,
      ];

      final original = colors();
      expect(original, hasLength(81));
      expect(original, everyElement(Colors.white));
      final fixed = tester.widget<Text>(
        find.descendant(of: square(clue), matching: find.byType(Text)),
      );
      expect(fixed.style!.color, Colors.black);
      expect(fixed.style!.fontSize, 30);
      expect(fixed.style!.fontWeight, FontWeight.normal);
      Border edges(int index) {
        final tile = tester.widget<Container>(
          find.descendant(
            of: squares.at(index),
            matching: find.byType(Container),
          ),
        );
        return (tile.foregroundDecoration! as BoxDecoration).border! as Border;
      }

      final major = edges(0).left;
      final minor = edges(1).left;
      expect(major.width, 1.8);
      expect(minor.width, .5);
      expect(
        major.color.computeLuminance(),
        lessThan(minor.color.computeLuminance()),
      );
      for (var i = 0; i < 81; i++) {
        final row = i ~/ 9, col = i % 9;
        final border = edges(i);
        expect(border.left, col % 3 == 0 ? major : minor);
        expect(border.top, row % 3 == 0 ? major : minor);
        expect(border.right, col == 8 ? major : BorderSide.none);
        expect(border.bottom, row == 8 ? major : BorderSide.none);
      }
      final bounds = tester.getRect(grid);
      for (final selected in [clue, wrong, mark, blank]) {
        await tester.tap(square(selected));
        await tester.pump();
        expect(game.selectedCell, same(selected));
        expect(tester.getRect(grid), bounds);
        final paint = colors();
        final digit = selected == blank ? 0 : clue.userValue;
        for (var i = 0; i < 81; i++) {
          final cell = cells[i];
          final line = selected.row == cell.row || selected.col == cell.col;
          final match =
              digit != 0 &&
              (cell.userValue == digit || cell.marks.contains(digit));
          expect(paint[i] != original[i], line || match, reason: 'cell $i');
        }
        if (selected == clue) {
          final matched = paint[cells.indexOf(wrong)];
          expect(matched, paint[cells.indexOf(mark)]);
          expect(matched, isNot(paint[cells.indexOf(clue)]));
          final text = tester.widget<Text>(
            find.descendant(of: square(wrong), matching: find.byType(Text)),
          );
          expect(text.style!.color, Colors.red);
        }
      }
      await tester.tap(square(blank));
      await tester.pump();
      expect(colors(), original);
      expect(game.hearts, 2);
      expect(game.player.totalMistakes, 1);
      expect(mark.userValue, 0);
      expect(mark.marks, {clue.userValue});
      mark.setMarks([clue.userValue, clue.userValue % 9 + 1]);
      await tester.tap(square(clue));
      await tester.pump();
      expect(colors()[cells.indexOf(mark)], const Color(0xFFD6EBFF));
      await tester.tap(square(mark));
      await tester.pump();
      expect(colors()[cells.indexOf(clue)], Colors.white);
    },
  );

  test(
    'inspecting a clue protects the previous cell and keeps number-first entry usable',
    () {
      final clue = cells.firstWhere((c) => c.isInitial);
      final first = cells.firstWhere((c) => !c.isInitial);
      final next = cells.lastWhere((c) => !c.isInitial);
      final digit = game.board.solution[next.row][next.col];
      game.selectCell(first.row, first.col);
      game.selectCell(clue.row, clue.col);
      game.clearSelectedCell();
      game.selectNumber(digit);
      expect(first.userValue, 0);
      expect(clue.userValue, clue.initialValue);
      expect(game.selectedNumber, digit);
      game.selectCell(next.row, next.col);
      expect(next.userValue, digit);
      expect(game.selectedCell, isNull);
      expect(game.selectedNumber, isNull);
      expect(game.hearts, 3);

      game.toggleMarkMode();
      game.selectCell(next.row, next.col);
      expect(game.selectedCell, same(next));
      final candidate = game.board.solution[first.row][first.col];
      game.selectNumber(candidate);
      game.selectCell(first.row, first.col);
      expect(first.marks, {candidate});
      expect(next.userValue, digit);
      game.selectCell(clue.row, clue.col);
      game.toggleHintMode();
      expect(game.selectedCell, isNull);
      game.selectCell(first.row, first.col);
      expect(game.hintMode, isFalse);
      expect(game.selectedCell, isNull);
      expect(first.marks, isEmpty);
      expect(first.userValue, game.board.solution[first.row][first.col]);
      game.selectCell(clue.row, clue.col);
      game.restartLevel();
      expect(game.selectedCell, isNull);
    },
  );
}
