import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/main.dart';
import 'package:game_nest/services/billing_service.dart';
import 'package:game_nest/services/remote_config_service.dart';
import 'package:game_nest/widgets/remote_config_gate.dart';
import 'package:game_nest/widgets/update_popup.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final remote = RemoteConfigService.instance;
  final billing = BillingService.instance;
  const optional = RemoteConfigSnapshot(latestVersion: '1.0.1');
  const forced = RemoteConfigSnapshot(forceUpdate: true, minBuild: 5);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    remote.resetForTest();
    billing.resetForTest();
  });
  tearDown(() {
    remote.resetForTest();
    billing.resetForTest();
  });

  testWidgets('optional updates overlay home without moving the app bar', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(369, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const GameNestApp());
    await tester.pumpAndSettle();
    final header = tester.getRect(find.byType(AppBar));
    remote.setStateForTest(optional);
    await tester.pumpAndSettle();
    expect(find.byType(UpdatePopup), findsOneWidget);
    expect(find.textContaining('GameNest 1.0.1'), findsOneWidget);
    expect(tester.getRect(find.byType(AppBar)), header);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    remote.setStateForTest(optional.copyWith(adsEnabled: false));
    await tester.pumpAndSettle();
    expect(find.byType(UpdatePopup), findsNothing);
    expect(tester.getRect(find.byType(AppBar)), header);
    remote.setStateForTest(optional.copyWith(latestVersion: '1.0.2'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(UpdatePopup), findsNothing);
    expect(find.text('GameNest'), findsOneWidget);
    remote.setStateForTest(optional.copyWith(latestVersion: '1.0.3'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(8, 80));
    await tester.pumpAndSettle();
    expect(find.byType(UpdatePopup), findsNothing);
  });

  testWidgets('an optional update waits for home and payment completion', (
    tester,
  ) async {
    await tester.pumpWidget(const GameNestApp());
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Playing')),
      ),
    );
    await tester.pumpAndSettle();
    remote.setStateForTest(optional);
    await tester.pumpAndSettle();
    expect(find.byType(UpdatePopup), findsNothing);
    billing.setStateForTest(const BillingState(purchasePending: true));
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.byType(UpdatePopup), findsNothing);
    billing.setStateForTest(const BillingState());
    await tester.pumpAndSettle();
    expect(find.text('Later'), findsOneWidget);
    remote.setStateForTest(forced);
    await tester.pumpAndSettle();
    expect(find.byType(UpdatePopup), findsOneWidget);
    expect(find.text('Later'), findsNothing);
    expect(find.text('Check Again'), findsOneWidget);
  });

  testWidgets(
    'required update stays locked until recheck, including a failed launch',
    (tester) async {
      billing.setStateForTest(const BillingState(purchasePending: true));
      // A malformed store URL fails deterministically without opening an
      // external browser or relying on the host platform's plugin behavior.
      remote.setStateForTest(forced.copyWith(playstoreUrl: 'https://[invalid'));
      await tester.pumpWidget(const GameNestApp());
      await tester.pumpAndSettle();
      expect(find.text('Payment in progress'), findsOneWidget);
      expect(find.byType(UpdatePopup), findsNothing);
      billing.setStateForTest(const BillingState());
      await tester.pumpAndSettle();
      expect(find.text('Update Required'), findsOneWidget);
      expect(find.text('Later'), findsNothing);
      expect(find.textContaining('1.0.0'), findsNothing);
      await tester.tapAt(const Offset(4, 10));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(UpdatePopup), findsOneWidget);
      await tester.tap(find.text('Update on Google Play'));
      await tester.pumpAndSettle();
      expect(find.textContaining('open Google Play.'), findsOneWidget);
      expect(find.text('GameNest'), findsNothing);
      remote.debugRefreshOverride = () async =>
          remote.setStateForTest(const RemoteConfigSnapshot());
      await tester.tap(find.text('Check Again'));
      await tester.pumpAndSettle();
      expect(find.byType(UpdatePopup), findsNothing);
      expect(find.text('GameNest'), findsOneWidget);
    },
  );

  testWidgets('both update popups fit small screens with enlarged text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => RemoteConfigGate(child: child!),
        home: const OptionalUpdatePrompt(child: Scaffold()),
      ),
    );
    for (final config in [optional, forced]) {
      remote.setStateForTest(config);
      await tester.pumpAndSettle();
      final action = find.text(
        config.needsForceUpdate ? 'Check Again' : 'Later',
      );
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
