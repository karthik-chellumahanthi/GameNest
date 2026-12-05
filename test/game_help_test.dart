import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/widgets/game_card.dart';
import 'package:game_nest/games/game_guides.dart';
import 'package:game_nest/main.dart';
import 'package:game_nest/screens/game_help_screen.dart';
import 'package:game_nest/services/game_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('every game offers help on setup, with no help on home cards', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.reset);
    final games = GameManager().getAvailableGames();
    expect(gameGuides.keys, unorderedEquals(games.map((g) => g.id)));
    await tester.pumpWidget(const GameNestApp());
    await tester.tap(find.byTooltip('Search games'));
    await tester.pumpAndSettle();
    for (final game in games) {
      await tester.enterText(find.byType(TextField), game.title);
      await tester.pumpAndSettle();
      final help = find.byTooltip('Help for ${game.title}');
      expect(find.byType(GameHelpButton), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(GameCard),
          matching: find.text(game.title),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(GameCard),
        findsNothing,
        reason: 'Opened ${game.title} setup',
      );
      await tester.tap(help);
      await tester.pumpAndSettle();
      expect(
        tester.widget<GameHelpScreen>(find.byType(GameHelpScreen)).gameId,
        game.id,
      );
      expect(find.text(gameGuides[game.id]!.goal), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });
}
