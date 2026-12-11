import 'reward_test_setup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flame/game.dart';
import 'package:game_nest/main.dart';
import 'package:game_nest/games/fruit_merge/orchard_board.dart';

void main() {
  configureRewardTests();
  testWidgets('home, drops, pause, exit, overflow and replay', (tester) async {
    SharedPreferences.setMockInitialValues({'fruit_merge_best': 11, 'gamenest_coin_balance': 5});
    await tester.pumpWidget(const GameNestApp());
    final card = find.text('Fruit Merge');
    await tester.drag(find.byType(GridView), const Offset(0, -360));
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('Personal best  11'), findsOneWidget);
    await tester.tap(find.text('Play'));
    await tester.pump();
    final widget = find.byType(GameWidget<OrchardBoard>);
    final game = tester.widget<GameWidget<OrchardBoard>>(widget).game!;
    await tester.tap(widget);
    await tester.pump();
    expect(game.model.fruits.length, 1);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    expect(game.active, false);
    await tester.tap(find.text('Resume'));
    await tester.pump();
    expect(game.active, true);
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.tap(find.text('Resume'));
    await tester.pump();
    game.model.spawn(0, 2, 8);
    game.model.spawn(0, 2.4, 8);
    game.update(.05);
    await tester.pump();
    expect(
      (await SharedPreferences.getInstance()).getInt('fruit_merge_best'),
      20,
    );
    final high = game.model.spawn(4, 6, 1.9)..entered = true;
    high.danger = 2;
    game.update(.05);
    await tester.pump();
    expect(find.text('Crate full'), findsOneWidget);
    final retained = game.model.spawn(5, 2, 10)..entered = true;
    final pending = (game.model.current, game.model.next);
    final reward = find.text('Watch ad to continue');
    await tester.ensureVisible(find.text('Spend 5 coins ('));
    await tester.tap(find.text('Spend 5 coins ('));
    await tester.pump();
    final rescued = tester.widget<GameWidget<OrchardBoard>>(widget).game!;
    expect(rescued.model.score, 20);
    expect(rescued.model.fruits, [retained]);
    expect((rescued.model.current, rescued.model.next), pending);
    expect(rescued.model.warning, 0);
    final positions = [retained.body.position.clone()];
    rescued.update(.1);
    expect([retained.body.position], positions);
    await tester.tap(widget);
    await tester.pump();
    expect(rescued.model.fruits.length, 2);
    rescued.model.spawn(4, 6, 1.9)
      ..entered = true
      ..danger = 2;
    rescued.update(.05);
    await tester.pump();
    expect(find.text('Crate full'), findsOneWidget);
    expect(reward, findsNothing);
    await tester.ensureVisible(find.text('Play Again'));
    await tester.tap(find.text('Play Again'));
    await tester.pump();
    expect(
      tester.widget<GameWidget<OrchardBoard>>(widget).game!.model.score,
      0,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
