import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/utils/dialog_helper.dart';
import 'package:game_nest/services/coin_wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('reward fallback, wallet debit and insufficient balance', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'gamenest_coin_balance': 5});
    var grants = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              if (await DialogHelper.showRewardPrompt(context)) grants++;
            },
            child: const Text('Hint'),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('Hint');
    await tap('Watch ad');
    expect(find.text('No ad available'), findsOneWidget);
    await tap('Cancel');
    expect(grants, 0);
    await tap('Hint');
    await tap('Spend 5 coins (');
    expect(grants, 1);
    expect(CoinWallet.instance.balance.value, 0);
    await tap('Hint');
    await tap('Spend 5 coins (');
    expect(find.text('Virtual Coins'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(grants, 1);
  });
}
