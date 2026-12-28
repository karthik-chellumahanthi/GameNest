import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/chess/chess_board.dart';
import 'package:game_nest/games/chess/chess_engine.dart';
import 'package:game_nest/games/chess/chess_game_screen.dart';
import 'package:game_nest/games/chess/chess_models.dart';
import 'package:game_nest/games/chess/chess_save.dart';
import 'package:game_nest/games/sudoku/controllers/sudoku_controller.dart';
import 'package:game_nest/games/sudoku/widgets/sudoku_widgets.dart';
import 'package:game_nest/main.dart';
import 'package:game_nest/models/game_model.dart';
import 'package:game_nest/screens/game_mode_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reward_test_setup.dart';

void main() {
  configureRewardTests();
  const friend = GameModeModel(mode: GameMode.friendMode);
  const bot = GameModeModel(
    mode: GameMode.botMode,
    difficulty: GameDifficulty.easy,
  );
  const black = GameModeModel(
    mode: GameMode.botMode,
    difficulty: GameDifficulty.easy,
    playAsWhite: false,
  );

  ChessMove move(
    ChessEngine engine,
    String code,
  ) => engine.allLegalMoves().firstWhere(
    (m) =>
        '${m.from.algebraic}${m.to.algebraic}${m.promotion?.symbol ?? ''}' ==
        code,
  );

  test('Chess keeps repetition counts across a save', () async {
    final prefs = await SharedPreferences.getInstance();
    final engine = ChessEngine();
    void cycle(ChessEngine position) {
      for (final code in ['g1f3', 'g8f6', 'f3g1', 'f6g8']) {
        position.makeMove(move(position, code));
      }
    }

    cycle(engine);
    await ChessSave(engine, false, false, null).write(prefs, friend);
    final restored = ChessSave.read(prefs, friend)!.engine;
    cycle(restored);
    expect(restored.status, ChessGameStatus.drawThreefold);
  });

  for (final codes in [
    ['e2e4', 'a7a6', 'e4e5', 'd7d5', 'e5d6'],
    ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'g8f6', 'e1g1'],
    ['a2a4', 'h7h5', 'a4a5', 'h5h4', 'a5a6', 'h4h3', 'a6b7', 'h3g2', 'b7a8N'],
  ]) {
    test('Chess restores special move ${codes.last} and Undo', () async {
      final prefs = await SharedPreferences.getInstance();
      final engine = ChessEngine();
      for (final code in codes) {
        expect(engine.makeMove(move(engine, code)), isTrue);
      }
      await ChessSave(engine, true, false, null).write(prefs, friend);
      final restored = ChessSave.read(prefs, friend)!;
      expect(restored.flipped, isTrue);
      expect(restored.engine.moveHistory, orderedEquals(engine.moveHistory));
      expect(restored.engine.turn, engine.turn);
      expect(restored.engine.capturedBlack, engine.capturedBlack);
      expect(restored.engine.board, engine.board);
      expect(
        restored.engine.castling.whiteKingSide,
        engine.castling.whiteKingSide,
      );
      while (engine.undoMove()) {
        expect(restored.engine.undoMove(), isTrue);
        expect(restored.engine.board, engine.board);
        expect(restored.engine.enPassantTarget, engine.enPassantTarget);
      }
    });
  }

  test(
    'Chess separates slots, preserves hint and continue, and drops bad or finished saves',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final engine = ChessEngine();
      final hint = move(engine, 'e2e4');
      await ChessSave(engine, false, true, hint).write(prefs, bot);
      expect(ChessSave.read(prefs, black), isNull);
      expect(ChessSave.read(prefs, friend), isNull);
      expect(
        ChessSave.read(prefs, const GameModeModel(mode: GameMode.botMode)),
        isNull,
      );
      await prefs.setString(ChessSave.key(friend), '{"moves":["a2a5"]}');
      expect(ChessSave.read(prefs, friend), isNull);
      final restored = ChessSave.read(prefs, bot)!;
      expect(restored.usedContinue, isTrue);
      expect(restored.hint, hint);
      for (final code in ['f2f3', 'e7e5', 'g2g4', 'd8h4']) {
        engine.makeMove(move(engine, code));
      }
      await ChessSave(engine, false, true, null).write(prefs, bot);
      expect(ChessSave.read(prefs, bot), isNull);
    },
  );

  testWidgets('Chess setup resumes a local game with flip and Undo intact', (
    tester,
  ) async {
    await tester.pumpWidget(const GameNestApp());
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const GameModeScreen(
          game: GameModel(
            id: 'chess',
            title: 'Chess',
            description: '',
            emoji: '',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play with Friend'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Start Game'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Game'));
    await tester.pumpAndSettle();
    for (final square in ['e2', 'e4']) {
      await tester.tap(find.byKey(ValueKey('chess_sq_$square')));
      await tester.pump();
    }
    await tester.tap(find.byTooltip('Flip board'));
    await tester.pump();
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.textContaining('saved on this device'), findsOneWidget);
    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume Game'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Two players'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Two players'));
    await tester.pumpAndSettle();
    expect(find.text("Black's turn"), findsOneWidget);
    expect(tester.widget<ChessBoard>(find.byType(ChessBoard)).flipped, isTrue);
    await tester.tap(find.byTooltip('Undo move'));
    await tester.pumpAndSettle();
    expect(find.text("White's turn"), findsOneWidget);
    expect(
      ChessSave.read(await SharedPreferences.getInstance(), friend),
      isNull,
    );
  });

  testWidgets(
    'Chess resumes a pending bot reply only once and reset clears that slot',
    (tester) async {
      final prefs = await SharedPreferences.getInstance();
      final engine = ChessEngine();
      engine.makeMove(move(engine, 'e2e4'));
      await ChessSave(engine, false, false, null).write(prefs, bot);
      var calls = 0;
      Widget screen() => MaterialApp(
        home: ChessGameScreen(
          gameMode: bot,
          botMovePicker: (engine, _) async {
            calls++;
            return move(engine, 'e7e5');
          },
        ),
      );
      for (var i = 0; i < 2; i++) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(screen());
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(ChessSave.read(prefs, bot)!.engine.moveCount, 2);
      }
      await tester.tap(find.byTooltip('Restart'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restart'));
      await tester.pumpAndSettle();
      expect(ChessSave.read(prefs, bot), isNull);
    },
  );

  testWidgets('Sudoku resumes after exit without counting time away', (
    tester,
  ) async {
    await tester.pumpWidget(const GameNestApp());
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    Future<SudokuController> open() async {
      nav.pushNamed('/sudoku');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Medium'));
      await tester.pumpAndSettle();
      return tester
          .element(find.byType(SudokuGridWidget))
          .read<SudokuController>();
    }

    final first = await open();
    final cell = first.board.cells
        .expand((row) => row)
        .firstWhere((c) => !c.isInitial);
    final wrong = first.board.solution[cell.row][cell.col] % 9 + 1;
    first.setCellValue(cell.row, cell.col, wrong);
    first.toggleHintMode();
    await tester.pump(const Duration(seconds: 7));
    await nav.maybePop();
    await tester.pumpAndSettle();
    final time = first.elapsedSeconds;
    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 4));
    final restored = await open();
    expect(restored.elapsedSeconds, time);
    expect(restored.getCellValue(cell.row, cell.col), wrong);
    expect(restored.hearts, 2);
    expect(restored.player.totalMistakes, 1);
    expect(restored.hintMode, isTrue);
    restored.restartLevel();
    expect(restored.getCellValue(cell.row, cell.col), 0);
    expect(restored.hearts, 3);
    expect(restored.elapsedSeconds, 0);
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'Sudoku isolates difficulties and keeps a used continue spent',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final first = SudokuController()..startOrResume(prefs, 'Hard');
      final cell = first.board.cells
          .expand((row) => row)
          .firstWhere((c) => !c.isInitial);
      final wrong = first.board.solution[cell.row][cell.col] % 9 + 1;
      for (var i = 0; i < 3; i++) {
        first.setCellValue(cell.row, cell.col, wrong);
      }
      first.continueAfterGameOver();
      first.dispose();
      final other = SudokuController()..startOrResume(prefs, 'Easy');
      expect(other.hearts, 3);
      other.dispose();
      final restored = SudokuController()..startOrResume(prefs, 'Hard');
      addTearDown(restored.dispose);
      expect(restored.hearts, 1);
      expect(restored.player.totalMistakes, 3);
      restored.setCellValue(cell.row, cell.col, wrong);
      expect(restored.gameOver, isTrue);
      expect(restored.canContinueAfterGameOver, isFalse);
      expect(SudokuController.savedRoundLevel(prefs, 'Hard'), isNull);
    },
  );

  test(
    'Sudoku discards a corrupted board and opens the next level after solving',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('sudoku_current_level_easy', 4);
      await prefs.setString('sudoku_v1_easy', '{"level":4,"cells":"invalid"}');
      final puzzle = SudokuController()..startOrResume(prefs, 'Easy');
      expect(puzzle.getCurrentLevel(), 4);
      for (final cell
          in puzzle.board.cells
              .expand((row) => row)
              .where((c) => !c.isInitial)) {
        puzzle.setCellValue(
          cell.row,
          cell.col,
          puzzle.board.solution[cell.row][cell.col],
        );
      }
      expect(puzzle.levelComplete, isTrue);
      expect(await puzzle.loadSavedLevel('Easy'), 5);
      puzzle.dispose();
      final next = SudokuController()..startOrResume(prefs, 'Easy');
      expect(next.getCurrentLevel(), 5);
      next.dispose();
    },
  );
}
