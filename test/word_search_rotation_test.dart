import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/arcade/session.dart';
import 'package:game_nest/games/word_search/word_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reward_test_setup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  configureRewardTests();
  late SharedPreferences prefs;

  setUpAll(() {
    WordSearch.read(File('assets/arcade/words.json').readAsStringSync());
  });
  setUp(() async {
    prefs = await SharedPreferences.getInstance();
  });

  Setup options(String collection, String mode, [String clock = 'Relax']) => {
    'Collection': collection,
    'Mode': mode,
    'Clock': clock,
  };

  void verifyBoard(WordSearch game, int count) {
    expect(game.words.toSet(), hasLength(count));
    expect(game.placed, hasLength(count));
    for (final word in game.words) {
      final path = game.placed[word]!;
      expect(path.map((i) => game.letters[i]).join(), word);
    }
  }

  test('every collection has enough unique words for each board size', () {
    for (final name in wordSpec.settings['Collection']!) {
      final pool = List<String>.from(WordSearch.dictionary['English'][name]);
      expect(pool, hasLength(90), reason: name);
      expect(pool.toSet(), hasLength(90), reason: name);
      for (final word in pool) {
        expect(word, matches(RegExp(r'^[A-Z]{3,15}$')));
      }
      for (final (size, count) in [(6, 5), (10, 8), (12, 12), (15, 15)]) {
        expect(
          pool.where((w) => w.length <= size).length,
          greaterThanOrEqualTo(count * 5),
          reason: name,
        );
      }
    }
  });

  test(
    'Expert uses the entire collection before recycling and avoids recent lists',
    () async {
      for (final name in wordSpec.settings['Collection']!) {
        final rounds = <Set<String>>[];
        for (int i = 0; i < 8; i++) {
          final game = WordSearch(
            options(name, 'Expert', i.isEven ? 'Relax' : 'Challenge'),
            prefs,
          );
          verifyBoard(game, 15);
          final selected = game.words.toSet();
          for (final recent in rounds.reversed.take(4)) {
            expect(
              selected.intersection(recent),
              isEmpty,
              reason: '$name round $i',
            );
          }
          rounds.add(selected);
          await game.saveRound();
        }
        expect(
          rounds.take(6).expand((words) => words).toSet(),
          hasLength(90),
          reason: name,
        );
      }
    },
  );

  test(
    'switching difficulties and reopening preserves recent words and the saved board',
    () async {
      final first = WordSearch(options('Animals', 'Hard'), prefs);
      await first.saveRound();
      await prefs.reload();
      final next = WordSearch(options('Animals', 'Easy', 'Challenge'), prefs);
      expect(next.words.where(first.words.contains), isEmpty);
      await next.saveRound();
      final loaded = WordSearch(first.options, prefs);
      loaded.restoreRound(SavedRound.read(prefs, first.id, first.options)!);
      await loaded.saveRound();
      expect(loaded.words, first.words);
      expect(loaded.letters, first.letters);
      final third = WordSearch(options('Animals', 'Medium'), prefs);
      expect(
        third.words.where([...first.words, ...next.words].contains),
        isEmpty,
      );
    },
  );

  test(
    'Daily is stable on one date and changes the next day regardless of play history',
    () async {
      for (final mode in wordSpec.settings['Mode']!) {
        final setup = options('Fruits', mode, 'Daily');
        final day = DateTime(2026, 12, 31);
        final today = WordSearch(setup, prefs, date: day);
        await WordSearch(options('Fruits', mode), prefs).saveRound();
        final again = WordSearch(setup, prefs, date: day);
        expect(again.words, today.words);
        expect(again.letters, today.letters);
        final tomorrow = WordSearch(setup, prefs, date: DateTime(2027, 1, 1));
        expect(today.words.where(tomorrow.words.contains), isEmpty);
      }
    },
  );

  testWidgets(
    'Play next opens a different word list after a completed puzzle',
    (tester) async {
      late WordSearch current;
      final spec = GameSpec(
        wordSpec.id,
        wordSpec.title,
        wordSpec.emoji,
        wordSpec.description,
        wordSpec.settings,
        (setup, storage) {
          current = WordSearch(setup, storage);
          return current;
        },
      );
      await tester.pumpWidget(MaterialApp(home: ArcadeScreen(spec)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Play'));
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      final first = current;
      final board = tester.getRect(
        find.byKey(const ValueKey('board_word_search')),
      );
      Offset point(int i) => board.topLeft + first.center(i) * board.width;
      for (final path in first.placed.values) {
        final finger = await tester.startGesture(point(path.first));
        await finger.moveTo(point(path.last));
        await finger.up();
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(first.solved, isTrue);
      await tester.tap(find.text('Play next'));
      await tester.pumpAndSettle();
      expect(current.words.where(first.words.contains), isEmpty);
      expect(current.found, isEmpty);
      expect(find.text('Start a new game?'), findsNothing);
    },
  );
}
