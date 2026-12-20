import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('home opens the full store catalog and separate terms', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 680);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    SharedPreferences.setMockInitialValues({'gamenest_coin_balance': 230});
    await tester.pumpWidget(const GameNestApp());
    await tester.pumpAndSettle();
    final store = find.byTooltip('Store');
    final search = find.byTooltip('Search games');
    final balance = find.byTooltip('230 coins');
    expect(tester.getCenter(balance).dx, greaterThan(tester.getCenter(store).dx));
    expect(tester.getCenter(balance).dx, lessThan(tester.getCenter(search).dx));
    expect(tester.getCenter(store).dx, lessThan(tester.getCenter(search).dx));
    await tester.tap(store);
    await tester.pumpAndSettle();
    expect(find.text('Checkout is currently unavailable.'), findsOneWidget);
    for (final price in [
      '₹15 / month',
      '₹120 / year',
      '₹230',
      '₹12',
      '₹25',
      '₹40',
    ]) {
      await tester.scrollUntilVisible(find.text(price), 120);
      expect(find.text(price), findsOneWidget);
    }
    final terms = find.widgetWithText(TextButton, 'Terms & Conditions');
    await tester.scrollUntilVisible(terms, 100);
    await tester.tap(terms);
    await tester.pumpAndSettle();
    expect(find.text('Ad-Free Pass coverage'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Future games and features'),
      120,
    );
    await tester.scrollUntilVisible(find.text('Changing passes'), 150);
    expect(find.textContaining('manage your renewal in Google Play'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Refunds and billing issues'), 150);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('450 coins'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
