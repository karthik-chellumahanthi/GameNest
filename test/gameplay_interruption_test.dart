import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/utils/connectivity_helper.dart';
import 'package:game_nest/core/utils/dialog_helper.dart';
import 'package:game_nest/core/widgets/game_lifecycle.dart';
import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:game_nest/games/arcade/game_screen.dart';
import 'package:game_nest/games/emoji_pop/emoji_pop_screen.dart';
import 'package:game_nest/games/tube_sort/tube_sort.dart';
import 'package:game_nest/services/account_service.dart';
import 'package:game_nest/services/ad_service.dart';
import 'package:game_nest/services/coin_wallet.dart';
import 'package:game_nest/services/remote_config_service.dart';
import 'package:game_nest/widgets/remote_config_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final config = RemoteConfigService.instance;
  final account = AccountService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ConnectivityHelper.debugHasInternetOverride = () async => true;
  });
  tearDown(() {
    ConnectivityHelper.debugHasInternetOverride = null;
    account.resetForTest();
    CoinWallet.instance.resetForTest();
    AdService.instance.resetForTest();
    config.resetForTest();
  });

  void phone(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 760);
    addTearDown(tester.view.reset);
  }

  testWidgets(
    'a pending debit survives Back and a background pause exactly once',
    (tester) async {
      phone(tester);
      account.setStateForTest(
        const AccountSnapshot(signedInUid: 'test_user', cachedCoinBalance: 5),
      );
      final response = Completer<Map<String, dynamic>>();
      var calls = 0;
      account.debugDebitTransport = (payload) {
        calls++;
        return response.future;
      };
      await tester.pumpWidget(
        const MaterialApp(home: ArcadeScreen(tubeSortSpec)),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Play'));
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+1 Tube'));
      await tester.pumpAndSettle();
      expect(CoinWallet.instance.balance.value, 5);
      await tester.tap(find.text('Spend 5 coins ('));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, 1);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.textContaining('Spending 5 coins'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      response.complete({'balanceAfter': 0});
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();
      expect(CoinWallet.instance.balance.value, 0);
      expect(find.text('+1 Tube'), findsNothing);
      expect(calls, 1);
      expect(DialogHelper.rewardInProgress, isFalse);
    },
  );

  testWidgets('maintenance pauses live gameplay until explicit resume', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => RemoteConfigGate(child: child!),
        home: const EmojiPopScreen(),
      ),
    );
    await tester.pump();
    config.setStateForTest(const RemoteConfigSnapshot(maintenanceMode: true));
    await tester.pump();
    expect(find.text('Under Maintenance'), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    config.setStateForTest(const RemoteConfigSnapshot());
    await tester.pump();
    expect(find.text('PAUSED'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pump();
    expect(find.text('PAUSED'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('pause mask follows the live banner and Android bottom inset', (
    tester,
  ) async {
    phone(tester);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    await tester.pumpWidget(
      MaterialApp(
        home: GameLifecycle(
          gameId: 'chess',
          onPause: () {},
          onResume: () {},
          child: const Scaffold(
            bottomNavigationBar: GameplayBannerSpace(
              gameId: 'chess',
              banner: SizedBox(width: 320, height: 100),
            ),
          ),
        ),
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    final dim = find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == Colors.black54,
    );
    expect(tester.getBottomLeft(dim).dy, 760 - 116 - 48);
    AdService.instance.setBannersEnabled(false);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(dim).dy, 760);
  });

  testWidgets('turning ads off during a round leaves coins available', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ContinueRewardButtons(onReward: () {})),
      ),
    );
    expect(find.text('Watch ad to continue'), findsOneWidget);
    config.setStateForTest(const RemoteConfigSnapshot(adsEnabled: false));
    await tester.pump();
    expect(find.text('Watch ad to continue'), findsNothing);
    expect(find.text('Spend 5 coins ('), findsOneWidget);
  });
}
