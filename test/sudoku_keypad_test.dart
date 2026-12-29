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

  test(
    'duplicate answers cost a heart in either input order on every difficulty',
    () {
      final game = SudokuController();
      addTearDown(game.dispose);
      for (final difficulty in ['Easy', 'Medium', 'Hard', 'Extreme']) {
        game.initGame(difficulty: difficulty);
        game.stopTimer();
        final board = game.board;
        final remaining = board.remainingByDigit;
        final cell = board.cells
            .expand((r) => r)
            .firstWhere(
              (c) =>
                  !c.isInitial &&
                  board
                      .confirmedPeersOf(c)
                      .any((peer) => remaining[peer.userValue] > 0),
            );
        final digit = board
            .confirmedPeersOf(cell)
            .firstWhere((peer) => remaining[peer.userValue] > 0)
            .userValue;
        game.selectCell(cell.row, cell.col);
        game.selectNumber(digit);
        expect(cell.userValue, digit);
        expect(game.hearts, 2);
        game.clearCell(cell.row, cell.col);
        game.selectNumber(digit);
        game.selectCell(cell.row, cell.col);
        expect(cell.userValue, digit);
        expect(game.hearts, 1);
        expect(game.player.totalMistakes, 2);
        expect(board.remainingByDigit, remaining);
      }
    },
  );

  test(
    'correct and hinted digits stay locked through resume until restart',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final game = SudokuController()..startOrResume(prefs, 'Hard');
      final original = game.board.remainingByDigit;
      final blanks = game.board.cells
          .expand((r) => r)
          .where((c) => !c.isInitial);
      final entered = blanks.first;
      final hinted = blanks.last;
      final answer = game.board.solution[entered.row][entered.col];
      final reveal = game.board.solution[hinted.row][hinted.col];
      game.selectNumber(answer);
      game.selectCell(entered.row, entered.col);
      game.toggleHintMode();
      game.selectCell(hinted.row, hinted.col);
      final expected = [...original];
      expected[answer]--;
      expected[reveal]--;
      expect(game.board.remainingByDigit, expected);
      game.dispose();

      final resumed = SudokuController()..startOrResume(prefs, 'Hard');
      addTearDown(resumed.dispose);
      expect(resumed.board.remainingByDigit, expected);
      for (final cell in [entered, hinted]) {
        final row = cell.row, col = cell.col;
        final digit = resumed.board.solution[row][col];
        final other = expected.asMap().keys.firstWhere(
          (n) => n != digit && expected[n] > 0,
        );
        resumed.selectCell(row, col);
        expect(resumed.selectedCell, same(resumed.board.getCell(row, col)));
        resumed.clearSelectedCell();
        expect(resumed.getCellValue(row, col), digit);
        resumed.selectNumber(other);
        expect(resumed.selectedNumber, other);
        resumed.selectCell(row, col);
        resumed.setCellValue(row, col, other);
        resumed.clearCell(row, col);
        resumed.board.setCellValue(row, col, other);
        resumed.board.clearCell(row, col);
        expect(resumed.getCellValue(row, col), digit);
        expect(resumed.isInitialCell(row, col), isFalse);
        expect(resumed.hearts, 3);
        expect(resumed.player.totalMistakes, 0);
        expect(resumed.board.remainingByDigit, expected);
        resumed.selectNumber(
          other,
        ); // Deselect before inspecting the next cell.
      }
      resumed.restartLevel();
      expect(resumed.board.remainingByDigit, original);
      expect(resumed.getCellValue(entered.row, entered.col), 0);
      expect(resumed.getCellValue(hinted.row, hinted.col), 0);
    },
  );

  testWidgets('only correct placements reduce the count and disable the key', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    final game = SudokuController()
      ..initGame(difficulty: 'Hard')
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
    final cells = game.board.cells.expand((r) => r);
    Finder key(int n) => find.byKey(ValueKey('sudoku-key-$n'));
    String count(int n) => tester
        .widgetList<Text>(
          find.descendant(of: key(n), matching: find.byType(Text)),
        )
        .last
        .data!;
    for (var n = 1; n <= 9; n++) {
      final clues = cells.where((c) => c.initialValue == n).length;
      expect(count(n), '${9 - clues}');
    }
    final slots = cells
        .where((c) => !c.isInitial && game.board.solution[c.row][c.col] == 8)
        .toList();
    final wrong = cells.firstWhere(
      (c) => !c.isInitial && game.board.solution[c.row][c.col] != 8,
    );
    final start = tester.getRect(find.byType(SudokuGridWidget));
    final keyBounds = tester.getRect(key(8));
    final last = slots.last;
    game.toggleMarkMode();
    game.setCellValue(last.row, last.col, 8);
    expect(last.marks, {8});
    game.toggleMarkMode();
    game.setCellValue(wrong.row, wrong.col, 8);
    await tester.pump();
    expect(count(8), '${slots.length}');
    for (final cell in slots.take(slots.length - 1)) {
      game.setCellValue(cell.row, cell.col, 8);
    }
    await tester.pump();
    expect(count(8), '1');
    expect(tester.widget<ElevatedButton>(key(8)).enabled, isTrue);
    game.selectCell(last.row, last.col);
    await tester.tap(key(8));
    await tester.pumpAndSettle();
    expect(count(8), '0');
    expect(tester.widget<ElevatedButton>(key(8)).enabled, isFalse);
    expect(tester.getRect(key(8)), keyBounds);
    expect(tester.getRect(find.byType(SudokuGridWidget)), start);
    expect(wrong.userValue, 8);
    game.selectCell(wrong.row, wrong.col);
    await tester.tap(find.byIcon(Icons.backspace_outlined));
    await tester.pump();
    expect(wrong.userValue, 0);
    await tester.tap(key(8));
    game.selectNumber(8);
    game.setCellValue(wrong.row, wrong.col, 8);
    expect(wrong.userValue, 0);
    expect(game.selectedNumber, isNull);
    expect(game.hearts, 2);
    game.toggleMarkMode();
    await tester.pump();
    expect(tester.widget<ElevatedButton>(key(8)).enabled, isFalse);
    game.restartLevel();
    game.stopTimer();
    await tester.pump();
    expect(count(8), '${slots.length}');
    expect(tester.widget<ElevatedButton>(key(8)).enabled, isTrue);
    expect(tester.takeException(), isNull);
  });
}
