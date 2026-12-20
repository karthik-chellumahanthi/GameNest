import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/core/utils/dialog_helper.dart';
import 'package:game_nest/services/ad_service.dart';
import 'package:game_nest/services/billing_service.dart';
import 'package:game_nest/services/messaging_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:game_nest/services/remote_config_service.dart';
import 'package:game_nest/widgets/remote_config_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RemoteConfigService.instance.resetForTest();
    AdService.instance.resetForTest();
  });

  tearDown(() {
    RemoteConfigService.instance.resetForTest();
    AdService.instance.resetForTest();
  });

  test('RemoteConfigSnapshot semver and update flags behave accurately', () {
    expect(RemoteConfigSnapshot.compareSemver('1.0.0', '1.0.1'), lessThan(0));
    expect(RemoteConfigSnapshot.compareSemver('1.0.2+5', '1.0.2'), 0);
    expect(RemoteConfigSnapshot.compareSemver('v1.1.0', '1.0.9'), greaterThan(0));

    const forceNeeded = RemoteConfigSnapshot(
      forceUpdate: true,
      minVersion: '1.0.1',
      latestVersion: '1.0.2',
      currentVersion: '1.0.0',
    );
    expect(forceNeeded.needsForceUpdate, isTrue);
    expect(forceNeeded.hasOptionalUpdate, isFalse);

    const optionalOnly = RemoteConfigSnapshot(
      forceUpdate: false,
      minVersion: '1.0.0',
      latestVersion: '1.0.2',
      currentVersion: '1.0.1',
    );
    expect(optionalOnly.needsForceUpdate, isFalse);
    expect(optionalOnly.hasOptionalUpdate, isTrue);
    expect(const RemoteConfigSnapshot(forceUpdate: true, currentBuild: 2, minBuild: 3).blocksAccess, isTrue);
  });

  testWidgets('RemoteConfigGate enforces maintenance_mode and force_update', (
    tester,
  ) async {
    var refreshed = 0;
    RemoteConfigService.instance.debugRefreshOverride = () async {
      refreshed++;
      RemoteConfigService.instance.setStateForTest(
        const RemoteConfigSnapshot(
          initialized: true,
          maintenanceMode: false,
          forceUpdate: false,
          currentVersion: '1.0.0',
          minVersion: '1.0.0',
          latestVersion: '1.0.0',
        ),
      );
    };

    RemoteConfigService.instance.setStateForTest(
      const RemoteConfigSnapshot(
        initialized: true,
        maintenanceMode: true,
        maintenanceMessage: 'Back shortly for maintenance.',
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: RemoteConfigGate(child: Scaffold(body: Text('Game Home'))),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Under Maintenance'), findsOneWidget);
    expect(find.text('Back shortly for maintenance.'), findsOneWidget);
    expect(find.text('Game Home'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(refreshed, 1);
    expect(find.text('Game Home'), findsOneWidget);

    RemoteConfigService.instance.setStateForTest(
      const RemoteConfigSnapshot(
        initialized: true,
        forceUpdate: true,
        minVersion: '1.0.1',
        latestVersion: '1.0.2',
        currentVersion: '1.0.0',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Update Required'), findsOneWidget);
    expect(find.text('Update on Google Play'), findsOneWidget);
    expect(find.text('Game Home'), findsNothing);
  });

  testWidgets('Gate protects an open game and lets pending payment settle', (tester) async {
    final billing = BillingService.instance;
    addTearDown(billing.resetForTest);
    final key = MessagingService.instance.navigatorKey;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      builder: (_, child) => RemoteConfigGate(child: child!),
      home: const Scaffold(body: Text('Home')),
    ));
    key.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Playing'))));
    await tester.pumpAndSettle();
    billing.setStateForTest(const BillingState(purchasePending: true));
    RemoteConfigService.instance.setStateForTest(const RemoteConfigSnapshot(maintenanceMode: true));
    await tester.pumpAndSettle();
    expect(find.text('Payment in progress'), findsOneWidget);
    expect(find.text('Playing'), findsNothing);
    MessagingService.instance.handleOpenedMessageForTest(const RemoteMessage(data: {'route': '/store'}));
    billing.setStateForTest(const BillingState(purchasePending: false));
    await tester.pumpAndSettle();
    expect(find.text('Under Maintenance'), findsOneWidget);
    RemoteConfigService.instance.setStateForTest(const RemoteConfigSnapshot());
    await tester.pumpAndSettle();
    expect(find.text('Playing'), findsOneWidget);
  });

  testWidgets('ads_enabled false disables banners and hides Watch ad prompt', (
    tester,
  ) async {
    RemoteConfigService.instance.setStateForTest(
      const RemoteConfigSnapshot(initialized: true, adsEnabled: false),
    );

    expect(AdService.instance.isBannerEnabledForGame('chess'), isFalse);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => DialogHelper.showRewardPrompt(
              context,
              gameId: 'chess',
              reason: 'hint',
            ),
            child: const Text('Open Reward'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Reward'));
    await tester.pumpAndSettle();

    expect(find.text('Watch ad'), findsNothing);
    expect(find.text('Spend 5 coins to unlock a hint.'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Spend 5 coins ('), findsOneWidget);
    expect(find.textContaining('Watch an ad'), findsNothing);
  });
}

