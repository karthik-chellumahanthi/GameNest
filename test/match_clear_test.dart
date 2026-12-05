import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/arcade/session.dart';
import 'package:game_nest/games/block_blast/block_blast.dart';
import 'package:game_nest/games/gem_crush/gem_crush.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SingleCellTray extends Fake implements Random {
  @override
  int nextInt(int max) => 0;
}

class _TestBlocks extends BlockBlast {
  _TestBlocks(super.options, super.prefs);
  final _pieces = _SingleCellTray();
  @override
  Random get random => _pieces;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<Finder> play(WidgetTester tester, GameSpec spec, Session game) async {
    final fixture = GameSpec(
      spec.id,
      spec.title,
      spec.emoji,
      spec.description,
      spec.settings,
      (_, _) => game,
    );
    await tester.pumpWidget(MaterialApp(home: ArcadeScreen(fixture)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    return find.byKey(ValueKey('board_${spec.id}'));
  }

  Future<void> expectAnimating(WidgetTester tester, Finder board) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final paint = find.descendant(
      of: board,
      matching: find.byType(CustomPaint),
    );
    final previous = tester.widget<CustomPaint>(paint).painter;
    await tester.pump(const Duration(milliseconds: 16));
    expect(
      tester.widget<CustomPaint>(paint).painter,
      isNot(same(previous)),
      reason: 'The board must repaint while the clear effect is visible.',
    );
  }

  testWidgets(
    'Gem Crush animates a swipe and its next cascade without another touch',
    (tester) async {
      final gems = GemCrush({'Mode': '30 Moves'}, prefs);
      final colors = List.generate(64, (i) => (i ~/ 8 * 3 + i % 8) % 6)
        ..[36] = 2
        ..[43] = 2
        ..[28] = 4
        ..[37] = 4
        ..[38] = 4;
      gems.loadTestBoard(colors);
      final board = await play(tester, gemCrushSpec, gems);
      final rect = tester.getRect(board);
      final start =
          rect.topLeft + gems.center(35).scale(rect.width, rect.height);
      // A fast downward swipe may skip the adjacent cell in pointer events.
      final finger = await tester.startGesture(start);
      await finger.moveBy(Offset(0, rect.height / 4));
      await finger.up();
      expect(gems.movesLeft, 29);
      expect(gems.score, 75);
      await expectAnimating(tester, board);
      await tester.pumpAndSettle(const Duration(milliseconds: 40));
      expect(gems.score, greaterThanOrEqualTo(225));
      expect(gems.movesLeft, 29);
      expect(gems.needsTick, isFalse);
      final cells = gems.boardSnapshot;
      for (int i = 0; i < 64; i++) {
        for (final step in [if (i % 8 < 6) 1, if (i < 48) 8]) {
          final color = cells[i].$1;
          if (color < 6) {
            expect(
              cells[i + step].$1 == color && cells[i + step * 2].$1 == color,
              isFalse,
            );
          }
        }
      }
    },
  );

  testWidgets(
    'Block Blast clears a crossing row and column and repaints until the flash is gone',
    (tester) async {
      final blocks = _TestBlocks({'Mode': 'Classic'}, prefs);
      for (int i = 1; i < 8; i++) {
        for (final (r, c) in [(0, i), (i, 0)]) {
          final slot = blocks.traySnapshot.indexWhere((piece) => piece != null);
          expect(blocks.placePiece(slot, r, c), isTrue);
        }
      }
      final board = await play(tester, blockBlastSpec, blocks);
      final rect = tester.getRect(board);
      final slot = blocks.traySnapshot.indexWhere((piece) => piece != null);
      await tester.tapAt(
        rect.topLeft + Offset((slot + .5) / 3 * rect.width, 1.23 * rect.width),
      );
      await tester.tapAt(
        rect.topLeft + Offset(.0975 * rect.width, .0875 * rect.width),
      );
      expect(blocks.detail, contains('Lines 2'));
      expect(blocks.boardSnapshot.every((v) => v == 0), isTrue);
      await expectAnimating(tester, board);
      await tester.pumpAndSettle();
      expect(blocks.needsTick, isFalse);
    },
  );
}
