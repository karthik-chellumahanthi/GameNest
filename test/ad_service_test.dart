import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/utils/connectivity_helper.dart';
import 'package:game_nest/core/utils/dialog_helper.dart';
import 'package:game_nest/core/widgets/game_lifecycle.dart';
import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:game_nest/services/ad_service.dart';
import 'package:game_nest/services/coin_wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    ConnectivityHelper.debugHasInternetOverride = () async => true;
  });

  tearDown(() {
    ConnectivityHelper.debugHasInternetOverride = null;
    AdService.instance.resetForTest();
  });

  testWidgets('AdService uses test ad units everywhere until enabled', (
    tester,
  ) async {
    expect(AdService.instance.isSupported, isFalse);
    expect(AdService.useLiveAdUnits, isFalse);
    expect(
      AdService.instance.bannerAdUnitId,
      'ca-app-pub-3940256099942544/9214589741',
    );
    expect(
      AdService.instance.rewardedAdUnitId,
      'ca-app-pub-3940256099942544/5224354917',
    );
    expect(await AdService.instance.ensureInitialized(), isFalse);
    expect(await AdService.instance.showRewardedAd(), isFalse);
  });

  testWidgets('GameplayBannerSpace renders AdService banner and clears space', (
    tester,
  ) async {
    AdService.instance.debugBannerBuilder = (_) => const SizedBox(
      key: Key('fake_banner'),
      width: 320,
      height: 100,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          bottomNavigationBar: GameplayBannerSpace(),
          body: SizedBox.expand(),
        ),
      ),
    );

    expect(find.byKey(const Key('fake_banner')), findsOneWidget);
    final bannerBox = tester.getSize(find.byKey(const Key('fake_banner')));
    expect(bannerBox.height, lessThanOrEqualTo(gameplayBannerSlotHeight));

    AdService.instance.setBannersEnabled(false);
    await tester.pump();
    expect(find.byKey(const Key('fake_banner')), findsNothing);
  });

  testWidgets('DialogHelper grants reward when rewarded ad completes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'gamenest_coin_balance': 5});
    var earned = false;
    AdService.instance.debugShowRewardedOverride = () async {
      earned = true;
      return true;
    };

    var grants = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: const GameplayBannerSpace(),
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async {
                  if (await DialogHelper.showRewardPrompt(context)) grants++;
                },
                child: const Text('Hint'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Hint'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watch ad'));
    await tester.pumpAndSettle();

    expect(earned, isTrue);
    expect(grants, 1);
    expect(find.text('No ad available'), findsNothing);
    expect(CoinWallet.instance.balance.value, 5);
  });

  testWidgets('DialogHelper falls back to coins if rewarded ad returns false', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'gamenest_coin_balance': 5});
    var calledOverride = false;
    AdService.instance.debugShowRewardedOverride = () async {
      calledOverride = true;
      return false;
    };

    var grants = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContinueRewardButtons(onReward: () => grants++),
        ),
      ),
    );

    await tester.tap(find.text('Watch ad to continue'));
    await tester.pumpAndSettle();

    expect(calledOverride, isTrue);
    expect(grants, 0);
    expect(find.text('No ad available'), findsOneWidget);
  });

  testWidgets(
    'GameLifecycle ignores app pause while a full-screen ad is showing',
    (tester) async {
      var pauses = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: GameLifecycle(
            onPause: () => pauses++,
            onResume: () {},
            child: const Scaffold(body: Center(child: Text('Playing'))),
          ),
        ),
      );

      AdService.instance.debugIsShowingAdOverride = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(pauses, 0);
      expect(find.text('Resume'), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      AdService.instance.debugIsShowingAdOverride = false;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(pauses, 1);
      expect(find.text('Resume'), findsOneWidget);
    },
  );
}
