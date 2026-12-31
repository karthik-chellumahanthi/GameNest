import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/utils/constants.dart';
import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:game_nest/games/arcade/catalog.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/arcade/session.dart';
import 'package:game_nest/games/chess/chess_board.dart';
import 'package:game_nest/games/chess/chess_models.dart';
import 'package:game_nest/games/connect_four/connect_four.dart';
import 'package:game_nest/games/emoji_pop/emoji_pop_game.dart';
import 'package:game_nest/games/fruit_merge/orchard.dart';
import 'package:game_nest/games/ludo/ludo_controller.dart';
import 'package:game_nest/games/ludo/ludo_game_screen.dart';
import 'package:game_nest/games/ludo/ludo_models.dart';
import 'package:game_nest/games/ludo/ludo_save.dart';
import 'package:game_nest/games/memory/controllers/memory_controller.dart';
import 'package:game_nest/games/memory/widgets/memory_card_widget.dart';
import 'package:game_nest/games/sudoku/controllers/sudoku_controller.dart';
import 'package:game_nest/games/sudoku/widgets/sudoku_widgets.dart';
import 'package:game_nest/games/tictactoe/widgets/tictactoe_widgets.dart';
import 'package:game_nest/main.dart';
import 'package:game_nest/screens/game_mode_screen.dart';
import 'package:game_nest/screens/home_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester, String id) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const GameNestApp());
    tester.state<NavigatorState>(find.byType(Navigator)).pushNamed('/$id');
    // Fruit Merge runs a continuous frame loop even on the result screen.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final action = find.text(label);
    await tester.ensureVisible(action);
    await tester.pump();
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  Future<void> goHome(WidgetTester tester) async {
    expect(
      find.byType(GameplayBannerSpace, skipOffstage: false),
      findsOneWidget,
    );
    await tap(tester, 'Home');
    expect(find.text('Exit Game?'), findsNothing);
    expect(find.byType(GameplayBannerSpace, skipOffstage: false), findsNothing);
    expect(find.text('Home'), findsNothing);
    expect(find.byType(HomeScreen), findsNothing);
    expect(tester.takeException(), isNull);
  }

  for (final id in ['memory', 'tictactoe', 'chess']) {
    testWidgets('$id returns to the same game mode setup after a win', (
      tester,
    ) async {
      await open(tester, id);
      final setup = tester.state(find.byType(GameModeScreen));
      await tap(tester, 'Play with Friend');
      await tap(tester, 'Start Game');
      expect(find.text('Home'), findsNothing);
      switch (id) {
        case 'memory':
          final match = tester
              .element(find.byType(MemoryCardWidget).first)
              .read<MemoryController>();
          for (final card in match.cards) {
            if (card.isMatched) continue;
            final index = match.cards.indexOf(card);
            final other = match.cards.indexWhere(
              (c) => c != card && c.emoji == card.emoji,
            );
            await match.flipCard(index);
            final flip = match.flipCard(other);
            await tester.pump(AppConstants.cardFlipDuration);
            await flip;
          }
        case 'tictactoe':
          for (final index in [0, 3, 1, 4, 2]) {
            await tester.tap(find.byType(TicTacToeCellWidget).at(index));
            await tester.pump();
          }
        case 'chess':
          // Fool's mate.
          for (final (r, c) in [
            (6, 5),
            (5, 5),
            (1, 4),
            (3, 4),
            (6, 6),
            (4, 6),
            (0, 3),
            (4, 7),
          ]) {
            tester
                .widget<ChessBoard>(find.byType(ChessBoard))
                .onSquareTap(BoardPos(r, c));
            await tester.pump();
          }
      }
      await tester.pumpAndSettle();
      await tap(tester, 'View board');
      expect(find.text('Home'), findsNothing);
      if (id == 'tictactoe') {
        await tap(tester, 'Show result');
      } else {
        await tester.tap(find.byTooltip('Show result'));
        await tester.pumpAndSettle();
      }
      await goHome(tester);
      expect(tester.state(find.byType(GameModeScreen)), same(setup));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  }

  testWidgets('Sudoku Home after a win or loss preserves the unlocked level', (
    tester,
  ) async {
    await open(tester, 'sudoku');
    await tap(tester, 'Easy');
    final game = tester
        .element(find.byType(SudokuGridWidget))
        .read<SudokuController>();
    for (final cell in game.board.cells.expand((row) => row)) {
      if (!cell.isInitial) {
        game.setCellValue(
          cell.row,
          cell.col,
          game.board.solution[cell.row][cell.col],
        );
      }
    }
    await tester.pumpAndSettle();
    expect(find.text('Level Complete!'), findsOneWidget);
    await goHome(tester);
    expect(find.text('Select Difficulty'), findsOneWidget);
    await tap(tester, 'Easy');
    expect(find.text('Level 2'), findsOneWidget);
    final cell = game.board.cells
        .expand((row) => row)
        .firstWhere((c) => !c.isInitial);
    for (int i = 0; i < 3; i++) {
      game.setCellValue(
        cell.row,
        cell.col,
        game.board.solution[cell.row][cell.col] % 9 + 1,
      );
    }
    await tester.pumpAndSettle();
    expect(find.text('Game Over!'), findsOneWidget);
    await goHome(tester);
    await tap(tester, 'Easy');
    expect(find.text('Level 2'), findsOneWidget);
    expect(game.hearts, 3);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Fruit Merge Home clears the ended crate and retains the best score',
    (tester) async {
      final prefs = await SharedPreferences.getInstance();
      final orchard = Orchard()
        ..score = 270
        ..over = true;
      await prefs.setString(
        'fruit_merge_round_v1',
        jsonEncode({
          'orchard': orchard.snapshot(),
          'aim': 4,
          'waitingForDrop': false,
        }),
      );
      await open(tester, 'fruit_merge');
      expect(find.text('Crate full'), findsOneWidget);
      await goHome(tester);
      expect(find.text('Play'), findsOneWidget);
      expect(find.text('Personal best  270'), findsOneWidget);
      expect(prefs.containsKey('fruit_merge_round_v1'), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Emoji Pop Home returns to its start screen after losing all lives',
    (tester) async {
      await open(tester, 'emoji_pop');
      await tester.ensureVisible(find.text('START GAME'));
      await tester.tap(find.text('START GAME'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.text('Game over'), findsOneWidget);
      await goHome(tester);
      expect(find.byType(EmojiPopStartScreen), findsOneWidget);
    },
  );

  testWidgets(
    'Ludo Home returns to player setup without a finished match to resume',
    (tester) async {
      final match = LudoController.match([
        PlayerType.human,
        PlayerType.human,
      ], teamMode: false);
      final lastMove = LudoController.restore({
        ...match.snapshot(),
        'rolled': true,
        'die': 1,
        'positions': [56, 56, 56, 55, -1, -1, -1, -1],
      });
      await LudoSave(await SharedPreferences.getInstance()).write(lastMove);
      await open(tester, 'ludo');
      await tap(tester, 'Resume match');
      final game = tester
          .widget<LudoGameScreen>(find.byType(LudoGameScreen))
          .match!;
      game.playCoin(game.validMoveCoinIds.single);
      await tester.pumpAndSettle();
      await goHome(tester);
      expect(find.text('Number of Players'), findsOneWidget);
      expect(find.text('Resume match'), findsNothing);
    },
  );

  testWidgets('Connect Four asks before leaving an unfinished series', (
    tester,
  ) async {
    final spec = GameSpec(
      fourSpec.id,
      fourSpec.title,
      fourSpec.emoji,
      fourSpec.description,
      fourSpec.settings,
      (settings, prefs) {
        final game = Four({...settings, 'Match': 'Best of three'}, prefs);
        for (final column in [0, 1, 0, 1, 0, 1, 0]) {
          game.place(column);
        }
        return game;
      },
    );
    await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Play'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(tester, 'Play');
    await tap(tester, 'Home');
    expect(find.textContaining('unfinished series'), findsOneWidget);
    await tap(tester, 'Cancel');
    expect(find.text('Next round'), findsOneWidget);
    await tap(tester, 'Home');
    await tap(tester, 'Exit');
    expect(find.byTooltip('Help for Connect Four'), findsOneWidget);
    expect(find.byType(GameplayBannerSpace), findsNothing);
  });

  testWidgets('Home on every arcade result returns to setup', (tester) async {
    for (final spec in arcadeGames) {
      final finished = GameSpec(
        spec.id,
        spec.title,
        spec.emoji,
        spec.description,
        spec.settings,
        (settings, prefs) => spec.start(settings, prefs)..result = 'Round over',
      );
      await tester.pumpWidget(
        MaterialApp(home: ArcadeScreen(finished, key: ValueKey(spec.id))),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Play'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(tester, 'Play');
      expect(find.text('Round over'), findsOneWidget, reason: spec.title);
      await goHome(tester);
      expect(
        find.byTooltip('Help for ${spec.title}'),
        findsOneWidget,
        reason: spec.title,
      );
    }
  });
}
