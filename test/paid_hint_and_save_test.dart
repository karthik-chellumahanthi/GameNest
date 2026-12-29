import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/arcade/session.dart';
import 'package:game_nest/games/number_merge/number_merge.dart';
import 'package:game_nest/games/sudoku/controllers/sudoku_controller.dart';
import 'package:game_nest/games/sudoku/widgets/sudoku_widgets.dart';
import 'package:game_nest/services/coin_wallet.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reward_test_setup.dart';

class _FailingSaves extends Fake implements SharedPreferences {
  bool throwOnWrite = false;
  bool recovered = false;
  int writes = 0;

  @override
  Object? get(String key) => null;

  @override
  int? getInt(String key) => null;

  @override
  Future<bool> setInt(String key, int value) async => true;

  @override
  Future<bool> setString(String key, String value) async {
    writes++;
    if (throwOnWrite) throw StateError('Storage unavailable');
    return recovered;
  }
}

void main() {
  configureRewardTests();

  testWidgets(
    'A paid hint corrects the final wrong entry with no empty cells',
    (t) async {
      SharedPreferences.setMockInitialValues({'gamenest_coin_balance': 10});
      CoinWallet.instance.resetForTest();
      final game = SudokuController()..initGame(difficulty: 'Easy');
      addTearDown(game.dispose);
      final board = game.board;
      final blanks = board.cells
          .expand((row) => row)
          .where((c) => !c.isInitial)
          .toList();
      final first = blanks.first;
      final correct = board.solution[first.row][first.col];
      final other = blanks.firstWhere(
        (c) => board.solution[c.row][c.col] != correct,
      );
      game.setCellValue(
        first.row,
        first.col,
        board.solution[other.row][other.col],
      );
      for (final cell in blanks.skip(1)) {
        game.setCellValue(
          cell.row,
          cell.col,
          board.solution[cell.row][cell.col],
        );
      }
      expect(board.isBoardFull(), isTrue);
      expect(game.canRequestHint, isTrue);
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: game,
          child: const MaterialApp(home: Scaffold(body: SudokuNumberPad())),
        ),
      );
      await t.tap(find.text('Hint'));
      await t.pumpAndSettle();
      await t.tap(find.byType(OutlinedButton).last);
      await t.pumpAndSettle();
      expect(CoinWallet.instance.balance.value, 5);
      game.selectCell(other.row, other.col);
      expect(game.hintMode, isTrue);
      game.selectCell(first.row, first.col);
      expect(game.levelComplete, isTrue);
      expect(game.canRequestHint, isFalse);
      expect(game.hearts, 2);
      expect(game.player.totalMistakes, 1);
      expect(first.userValue, correct);
      await t.pumpAndSettle();
      expect(CoinWallet.instance.balance.value, 5);
    },
  );

  testWidgets(
    '2048 reports rejected and failed writes, then confirms a successful retry',
    (t) async {
      final prefs = _FailingSaves();
      final spec = GameSpec(
        numberSpec.id,
        numberSpec.title,
        numberSpec.emoji,
        numberSpec.description,
        numberSpec.settings,
        (settings, _) => NumberMerge(settings, prefs),
      );
      await t.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
      await t.pumpAndSettle();
      await t.tap(find.text('Play'));
      await t.pumpAndSettle();
      for (final throws in [false, true]) {
        prefs.throwOnWrite = throws;
        final previous = prefs.writes;
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
        expect(prefs.writes, previous + 1);
        expect(
          find.textContaining('Could not save your latest progress'),
          findsOneWidget,
        );
        expect(find.textContaining('Your game is saved'), findsNothing);
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
      }
      prefs.throwOnWrite = false;
      prefs.recovered = true;
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(find.textContaining('Your game is saved'), findsOneWidget);
    },
  );
}
