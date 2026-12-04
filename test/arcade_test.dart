import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:game_nest/main.dart';
import 'package:game_nest/games/arcade/catalog.dart';
import 'package:game_nest/games/arcade/session.dart';
import 'package:game_nest/games/snake/snake.dart';
import 'package:game_nest/games/number_merge/number_merge.dart';
import 'package:game_nest/games/mines/mines.dart';
import 'package:game_nest/games/sliding/sliding.dart';
import 'package:game_nest/games/color_connect/color_connect.dart';
import 'package:game_nest/games/connect_four/connect_four.dart';
import 'package:game_nest/games/boxes/boxes.dart';
import 'package:game_nest/games/word_search/word_search.dart';
import 'package:game_nest/games/tower/tower.dart';
import 'package:game_nest/games/bricks/bricks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  Setup defaults(GameSpec spec) => {
    for (final e in spec.settings.entries) e.key: e.value.first,
  };
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  test('snake rejects reversal, grows, awards bonuses and wraps', () {
    final g = Snake({...defaults(snakeSpec), 'Mode': 'Endless'}, prefs);
    g.up(Offset.zero, const Offset(-1, 0));
    g.food = g.body.first + 1;
    g.eaten = 4;
    g.gold = true;
    g.advance();
    expect(g.score, 75);
    expect(g.body.length, 4);
    expect(g.body.contains(g.food), false);
    g.body
      ..clear()
      ..addAll([15, 14, 13]);
    g.advance();
    expect(g.body.first, 0);
  });
  test('2048 changes only on valid moves and restores undo', () {
    final g = NumberMerge(defaults(numberSpec), prefs);
    g.board.restore([2, 2, 2, 2, ...List.filled(12, 0)]);
    g.move(-1, 0);
    expect(g.score, 8);
    expect(g.board.take(2), [4, 4]);
    final resumed = NumberMerge(g.options, prefs);
    expect(resumed.board, g.board);
    resumed.actions.last.$2();
    expect(resumed.board.take(4), [2, 2, 2, 2]);
    resumed.board.restore([2, ...List.filled(15, 0)]);
    resumed.move(-1, 0);
    expect(resumed.board.where((v) => v != 0).length, 1);
  });
  test('mines first tap safe, correct count, flags optional for victory', () {
    final g = Mines(defaults(minesSpec), prefs);
    g.reveal(40);
    expect(g.bombs.length, 10);
    expect(g.bombs.contains(40), false);
    for (int i = 0; i < 81; i++) {
      if (!g.bombs.contains(i)) g.reveal(i);
    }
    expect(g.result, 'Field cleared!');
  });
  test('sliding shuffle always has a legal route to the solution', () {
    for (final mode in slidingSpec.settings['Mode']!) {
      final g = Sliding({...defaults(slidingSpec), 'Mode': mode}, prefs);
      expect(g.solved, false);
      while (g.trail.isNotEmpty && !g.finished) {
        g.play(g.trail.last);
      }
      expect(g.solved, true);
    }
  });
  test('computer finds win and completes horizontal connection', () {
    final g = Four({...defaults(fourSpec), 'Mode': 'Hard computer'}, prefs);
    for (final c in [0, 3, 0, 4, 1, 5, 1]) {
      g.place(c);
    }
    final col = g.choose();
    expect([2, 6], contains(col));
    g.place(col);
    expect(g.line.length, 4);
    expect(g.finished, true);
  });
  test('shared edge claims two boxes and keeps turn', () {
    final g = Boxes(defaults(boxesSpec), prefs);
    final shared = g.sides(0).toSet().intersection(g.sides(1).toSet()).single;
    for (final e in {...g.sides(0), ...g.sides(1)}..remove(shared)) {
      g.play(e);
    }
    final turn = g.turn;
    g.play(shared);
    expect(g.scores[turn - 1], 2);
    expect(g.turn, turn);
  });
  test('all bundled color puzzles have valid full-cover solutions', () {
    final json = File('assets/arcade/color_levels.json').readAsStringSync();
    ColorConnect.read(json);
    final data = jsonDecode(json) as Map;
    var count = 0;
    for (final entry in data.entries) {
      final n = int.parse(entry.key);
      for (final paths in entry.value) {
        final cells = <int>{};
        for (final path in paths) {
          int? last;
          for (final int i in path) {
            expect(i, inInclusiveRange(0, n * n - 1));
            expect(cells.add(i), true);
            if (last != null) {
              expect((i % n - last % n).abs() + (i ~/ n - last ~/ n).abs(), 1);
            }
            last = i;
          }
        }
        expect(cells.length, n * n);
        count++;
      }
    }
    expect(count, 300);
    final g = ColorConnect(defaults(colorSpec), prefs);
    for (final path in g.solution) {
      g.down(g.center(path.first));
      for (final i in path.skip(1)) {
        g.drag(g.center(i));
      }
      g.up(g.center(path.last), Offset.zero);
    }
    expect(g.finished, true);
  });
  test('word dictionaries place every word and accept reverse selection', () {
    WordSearch.read(File('assets/arcade/words.json').readAsStringSync());
    for (final mode in wordSpec.settings['Mode']!) {
      for (final language in wordSpec.settings['Language']!) {
        final g = WordSearch({
          ...defaults(wordSpec),
          'Mode': mode,
          'Language': language,
          'Clock': 'Daily',
        }, prefs);
        for (final w in g.words) {
          final p = g.placed[w]!;
          expect(p.map((i) => g.letters[i]).join(), w);
          g.down(g.center(p.last));
          g.up(g.center(p.first), Offset.zero);
        }
        expect(g.finished, true);
      }
    }
  });
  test('tower perfect streak and missed stack', () {
    final g = Tower(defaults(towerSpec), prefs);
    for (int i = 0; i < 5; i++) {
      g.x = g.blocks.last.left;
      g.up(Offset.zero, Offset.zero);
    }
    expect(g.score, 25);
    expect(g.blocks.last.width, greaterThan(.6));
    g.x = 1;
    g.up(Offset.zero, Offset.zero);
    expect(g.finished, true);
  });
  test('bricks rebound and lives', () {
    final g = Bricks(defaults(brickSpec), prefs);
    g.balls.add(Ball(const Offset(.5, .88), const Offset(0, .6)));
    g.tick(.05);
    expect(g.balls.single.v.dy, lessThan(0));
    for (int i = 0; i < 3; i++) {
      g.balls
        ..clear()
        ..add(Ball(const Offset(.1, 1.01), const Offset(0, .8)));
      g.tick(.05);
    }
    expect(g.finished, true);
  });
  for (final spec in arcadeGames) {
    testWidgets('${spec.title} launches from its home card and plays', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const GameNestApp());
      final card = find.text(spec.title);
      await tester.scrollUntilVisible(card, 250);
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await tester.pumpAndSettle();
      final play = find.widgetWithText(FilledButton, 'Play');
      await tester.scrollUntilVisible(
        play,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(play);
      await tester.pumpAndSettle();
      await tester.tap(play);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byTooltip('Pause'), findsOneWidget);
      final board = find.byKey(ValueKey('board_${spec.id}'));
      if (spec.id == 'mines') {
        await tester.longPress(board);
        await tester.pump();
        expect(find.textContaining('⚑ 9'), findsOneWidget);
      } else {
        await tester.tap(board);
        await tester.pump();
      }
      if (find.byTooltip('Pause').evaluate().isEmpty) {
        await tester.tap(find.text('Play again'));
        await tester.pump();
      }
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      expect(find.text('Resume'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
