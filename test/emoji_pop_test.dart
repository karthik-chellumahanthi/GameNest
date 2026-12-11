import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/emoji_pop/emoji_pop_game.dart'
    as emoji_pop_ui;
import 'package:game_nest/games/emoji_pop/emoji_pop_screen.dart';
import 'package:game_nest/games/emoji_pop/game_engine.dart';
import 'package:game_nest/games/emoji_pop/high_score_service.dart';
import 'package:game_nest/games/emoji_pop/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('EmojiPopStartScreen removes header symbols and navigates back directly',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const emoji_pop_ui.EmojiPopGame(),
                    ),
                  );
                },
                child: const Text('Open Emoji Pop'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Emoji Pop'));
    await tester.pumpAndSettle();

    expect(find.byType(emoji_pop_ui.EmojiPopStartScreen), findsOneWidget);
    expect(find.text('Gravity Rush 🚀'), findsOneWidget);
    expect(find.text('*'), findsNothing);
    expect(find.text('Normal'), findsOneWidget);
    expect(find.text('Hard'), findsOneWidget);
    expect(find.text('Extreme'), findsOneWidget);

    // Only the HOW TO PLAY section should contain apple/heart (not the header).
    expect(find.text('🍎'), findsOneWidget);
    expect(find.text('💖'), findsOneWidget);

    // Tap back button -> pops directly without confirmation dialog.
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('Exit Emoji Pop?'), findsNothing);
    expect(find.byType(emoji_pop_ui.EmojiPopStartScreen), findsNothing);
    expect(find.text('Open Emoji Pop'), findsOneWidget);
  });

  testWidgets('EmojiPopStartScreen difficulty selector launches chosen difficulty',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: emoji_pop_ui.EmojiPopGame()),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Extreme'));
    await tester.tap(find.text('Extreme'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('START GAME'));
    await tester.tap(find.text('START GAME'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final screen = tester.widget<EmojiPopScreen>(find.byType(EmojiPopScreen));
    expect(screen.difficulty, EmojiPopDifficulty.extreme);
  });

  testWidgets('EmojiPopScreen back button and system back show confirmation',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: emoji_pop_ui.EmojiPopGame()),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('START GAME'));
    await tester.tap(find.text('START GAME'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(EmojiPopScreen), findsOneWidget);

    // Tap HUD back button -> pauses and shows confirmation dialog.
    await tester.tap(
      find.descendant(
        of: find.byType(EmojiPopScreen),
        matching: find.byIcon(Icons.arrow_back),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Exit Game?'), findsOneWidget);

    // Cancel resumes and stays on EmojiPopScreen.
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Exit Game?'), findsNothing);
    expect(find.byType(EmojiPopScreen), findsOneWidget);

    // System back -> shows confirmation dialog, Exit pops back to EmojiPopStartScreen.
    final NavigatorState nav = tester.state(find.byType(Navigator));
    nav.maybePop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Exit Game?'), findsOneWidget);

    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();
    expect(find.byType(EmojiPopScreen), findsNothing);
    expect(find.byType(emoji_pop_ui.EmojiPopStartScreen), findsOneWidget);
  });

  group('EmojiPopGame difficulty mechanics', () {
    test('difficulty scales spawn interval, horizontal sway, and 2x star score', () {
      final engine = EmojiPopGame(
        screenWidth: 400,
        screenHeight: 600,
        difficulty: EmojiPopDifficulty.hard,
        random: Random(42),
      );

      expect(engine.baseEmojiSpeed, 180);
      expect(engine.currentSpawnInterval, 0.85);

      // Advance 30s in 0.5s steps while keeping lives topped up.
      for (var i = 0; i < 61; i++) {
        engine.gameState.lives = 3;
        engine.activeEmojis.clear();
        engine.update(0.5);
      }

      expect(engine.gameState.speedMultiplier, greaterThan(1.0));
      expect(engine.currentSpawnInterval, lessThan(0.85));

      // Horizontal sway keeps emoji within [halfSize, screenWidth - halfSize].
      final swaying = EmojiObject(
        x: 390,
        y: 100,
        type: EmojiType.apple,
        speed: 180,
        swayAmplitude: 40,
        swayFrequency: 3.0,
        swayPhase: 0.0,
      );
      engine.activeEmojis.add(swaying);
      engine.update(0.5);
      expect(swaying.x, lessThanOrEqualTo(400 - EmojiPopDifficulty.hard.emojiSize / 2));

      // Star power-up doubles points for subsequent catches.
      final star = EmojiObject(x: 100, y: 100, type: EmojiType.star, speed: 180);
      engine.tapEmoji(star);
      final afterStarScore = engine.gameState.score;

      final apple = EmojiObject(x: 150, y: 100, type: EmojiType.apple, speed: 180);
      engine.tapEmoji(apple);
      expect(engine.gameState.score - afterStarScore, 20);

      engine.dispose();
    });

    testWidgets('start screen shows top score per selected difficulty',
        (tester) async {
      final service = HighScoreService();
      await service.saveHighScore(120, EmojiPopDifficulty.normal);
      await service.saveHighScore(340, EmojiPopDifficulty.hard);
      await service.saveHighScore(560, EmojiPopDifficulty.extreme);

      await tester.pumpWidget(
        const MaterialApp(home: emoji_pop_ui.EmojiPopGame()),
      );
      await tester.pumpAndSettle();

      expect(find.text('TOP SCORE • NORMAL'), findsOneWidget);
      expect(find.text('120'), findsOneWidget);

      await tester.ensureVisible(find.text('Hard'));
      await tester.tap(find.text('Hard'));
      await tester.pumpAndSettle();
      expect(find.text('TOP SCORE • HARD'), findsOneWidget);
      expect(find.text('340'), findsOneWidget);

      await tester.ensureVisible(find.text('Extreme'));
      await tester.tap(find.text('Extreme'));
      await tester.pumpAndSettle();
      expect(find.text('TOP SCORE • EXTREME'), findsOneWidget);
      expect(find.text('560'), findsOneWidget);
    });

    testWidgets('EmojiWidget expands hitbox around catchable emojis',
        (tester) async {
      var tapped = false;
      final apple = EmojiObject(
        x: 100,
        y: 100,
        type: EmojiType.apple,
        speed: 135,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                EmojiWidget(
                  emoji: apple,
                  animation: null,
                  onTap: () => tapped = true,
                  screenHeight: 600,
                  size: 50,
                ),
              ],
            ),
          ),
        ),
      );

      // Visual circle is x in [75, 125]. Tap 8px outside it (x = 133) -> still hits!
      await tester.tapAt(const Offset(133, 100));
      await tester.pump();
      expect(tapped, isTrue);
    });

    test('waves never pair a bomb with another emoji', () {
      final engine = EmojiPopGame(
        screenWidth: 400,
        screenHeight: 600,
        difficulty: EmojiPopDifficulty.extreme,
      );

      for (var i = 0; i < 200; i++) {
        engine.activeEmojis.clear();
        engine.gameState.lives = 3;
        engine.update(engine.currentSpawnInterval);
        final bombs = engine.activeEmojis
            .where((e) => e.type == EmojiType.bomb)
            .length;
        if (bombs > 0) {
          expect(engine.activeEmojis.length, 1);
        }
      }

      engine.dispose();
    });
  });
}
