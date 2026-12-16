import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/services/messaging_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MessagingService.instance.resetForTest();
  });

  tearDown(() {
    MessagingService.instance.resetForTest();
  });

  test('normalizeNotificationRoute accepts safe routes and rejects invalid ones', () {
    expect(MessagingService.normalizeNotificationRoute('store'), '/store');
    expect(MessagingService.normalizeNotificationRoute('/profile'), '/profile');
    expect(MessagingService.normalizeNotificationRoute('sudoku'), '/sudoku');
    expect(MessagingService.normalizeNotificationRoute('/snake'), '/snake');
    expect(MessagingService.normalizeNotificationRoute('/chess'), isNull);
    expect(MessagingService.normalizeNotificationRoute('/unknown'), isNull);
    expect(MessagingService.normalizeNotificationRoute(null), isNull);
  });

  testWidgets('MessagingService shows foreground snackbar and opens Store route', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: MessagingService.instance.navigatorKey,
        scaffoldMessengerKey: MessagingService.instance.scaffoldMessengerKey,
        home: const Scaffold(body: Text('Home Body')),
      ),
    );

    MessagingService.instance.handleForegroundMessageForTest(
      const RemoteMessage(
        notification: RemoteNotification(
          title: 'Weekend Bonus',
          body: 'Check out the Store!',
        ),
        data: <String, dynamic>{'route': 'store'},
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Weekend Bonus: Check out the Store!'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);

    await tester.ensureVisible(find.text('Open'));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('GameNest Store'), findsOneWidget);
  });

  testWidgets('handleOpenedMessage navigates to safe route cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: MessagingService.instance.navigatorKey,
        scaffoldMessengerKey: MessagingService.instance.scaffoldMessengerKey,
        home: const Scaffold(body: Text('Home Body')),
      ),
    );

    MessagingService.instance.handleOpenedMessageForTest(
      const RemoteMessage(data: <String, dynamic>{'route': '/profile'}),
    );
    await tester.pumpAndSettle();

    expect(find.text('Profile'), findsOneWidget);
    expect(MessagingService.instance.state.value.lastOpenedRoute, '/profile');
  });
}
