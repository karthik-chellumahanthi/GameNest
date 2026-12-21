import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/theme/app_theme.dart';
import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:game_nest/games/arcade/game_controls.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/arcade/session.dart';
import 'package:game_nest/games/connect_four/connect_four.dart';
import 'package:game_nest/games/jump_garden/jump_garden.dart';
import 'package:game_nest/games/lamp_circuit/lamp_circuit.dart';
import 'package:game_nest/games/mines/mines.dart';
import 'package:game_nest/games/nonogram/nonogram.dart';
import 'package:game_nest/games/number_merge/number_merge.dart';
import 'package:game_nest/games/pipe_garden/pipe_garden.dart';
import 'package:game_nest/games/sliding/sliding.dart';
import 'package:game_nest/games/tube_sort/tube_sort.dart';
import 'package:game_nest/games/word_search/word_search.dart';
import 'package:game_nest/services/ad_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reward_test_setup.dart';

void main() {
  configureRewardTests();

  // Exercise the actual app theme, including its wide default button padding.
  Future<Session> start(
    WidgetTester tester,
    GameSpec spec, {
    Size size = const Size(320, 640),
    double scale = 1.4,
    Setup options = const {},
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    late Session session;
    final wrapped = GameSpec(
      spec.id,
      spec.title,
      spec.emoji,
      spec.description,
      spec.settings,
      (setup, prefs) => session = spec.start({...setup, ...options}, prefs),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: ArcadeScreen(wrapped),
      ),
    );
    await tester.pumpAndSettle();
    final play = find.text('Play');
    await tester.scrollUntilVisible(play, 150);
    await tester.ensureVisible(play);
    await tester.pumpAndSettle();
    await tester.tap(play);
    await tester.pump();
    return session;
  }

  Finder board(GameSpec spec) => find.byKey(ValueKey('board_${spec.id}'));

  for (final (size, scale, ads) in [
    (const Size(369, 800), 1.0, true),
    (const Size(320, 568), 1.6, true),
    (const Size(360, 700), 1.3, false),
  ]) {
    testWidgets(
      'Tube Sort bounds survive both undo modes, tube and reset at $size / $scale',
      (tester) async {
        AdService.instance.setBannersEnabled(ads);
        addTearDown(() => AdService.instance.setBannersEnabled(true));
        final game =
            await start(tester, tubeSortSpec, size: size, scale: scale)
                as TubeSort;
        final initial = tester.getRect(board(tubeSortSpec));
        expect(
          tester.getSize(find.byType(GameplayBannerSpace)).height,
          ads ? 116 : 0,
        );
        final reset = tester.getRect(find.byTooltip('Reset'));
        final undo = tester.getRect(find.byTooltip('Undo (1)'));
        expect(undo.height, 48);
        expect(reset.top, undo.top);
        expect(
          initial.bottom,
          lessThanOrEqualTo(
            tester.getTopLeft(find.byType(GameplayBannerSpace)).dy + .01,
          ),
        );
        void checkBounds() {
          expect(tester.getRect(board(tubeSortSpec)), initial);
          expect(tester.getRect(find.byTooltip('Reset')), reset);
          expect(tester.getSize(find.byType(ArcadeControls)).height, 48);
          expect(tester.takeException(), isNull);
        }

        // Make two real pours and undo them through the same UI as the player.
        game.loadTestTubes([
          [0, 0, 0, 1],
          [1, 1, 1, 0],
          [],
          [],
        ]);
        game.pour(0, 2);
        game.pour(1, 0);
        expect(game.moves, 2);
        tester.element(find.byType(ArcadeScreen)).markNeedsBuild();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Undo (1)'));
        await tester.pumpAndSettle();
        expect(game.moves, 1);
        checkBounds();
        expect(
          tester.getRect(find.byTooltip(TubeSort.rewardedUndoLabel)),
          undo,
        );
        await tester.tap(find.byTooltip(TubeSort.rewardedUndoLabel));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Watch ad'));
        await tester.pumpAndSettle();
        expect(game.moves, 0);
        checkBounds();
        await tester.tap(find.byTooltip('+1 Tube'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Watch ad'));
        await tester.pumpAndSettle();
        expect(game.tubeCount, 5);
        checkBounds();
        await tester.tap(find.byTooltip('Reset'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byTooltip('Undo (1)')), undo);
        checkBounds();
      },
    );
  }

  for (final spec in [
    numberSpec,
    slidingSpec,
    fourSpec,
    minesSpec,
    nonogramSpec,
    lampCircuitSpec,
    pipeGardenSpec,
    jumpGardenSpec,
    wordSpec,
  ]) {
    testWidgets('${spec.id} keeps its board in place across control changes', (
      tester,
    ) async {
      final prefs = await SharedPreferences.getInstance();
      if (spec == jumpGardenSpec) await prefs.setInt('jump_garden_unlocked', 2);
      final game = await start(
        tester,
        spec,
        options: spec == slidingSpec ? {'Tiles': 'Picture'} : const {},
      );
      final initial = tester.getRect(board(spec));
      switch (game) {
        case NumberMerge g:
          g.board.restore([2, 2, ...List.filled(g.board.length - 2, 0)]);
          await tester.drag(board(spec), const Offset(-100, 0));
          expect(g.undoState, isNotNull);
        case Sliding g:
          g.tiles = [1, 2, 3, 4, 5, 6, 0, 7, 8];
          g.play(7);
          await tester.tap(find.byTooltip('Preview'));
          expect(g.moves, 1);
          expect(g.preview, isTrue);
        case Four g:
          g.place(3);
        case Mines g:
          await tester.tap(find.byTooltip('Flag mode'));
          expect(g.flagMode, isTrue);
        case Nonogram g:
          await tester.tap(find.byTooltip('Fill ■'));
          expect(g.isCrossTool, isTrue);
        case LampCircuit g:
          g.hintCell = 0;
        case PipeGarden g:
          g.hintCell = 0;
        case JumpGarden g:
          g.select(1);
          g.deadEnd = true;
        case WordSearch g:
          g.found.addAll(g.placed);
      }
      tester.element(find.byType(ArcadeScreen)).markNeedsBuild();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getRect(board(spec)), initial);
      if (game is JumpGarden) {
        expect(find.byTooltip('Next level'), findsOneWidget);
        expect(find.byTooltip('Previous'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
