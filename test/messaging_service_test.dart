import 'dart:async';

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

  test(
    'topic sync waits for registration and handles repeated or changed IDs',
    () async {
      final ids = StreamController<String>(sync: true);
      addTearDown(ids.close);
      final topics = <String>[];
      await MessagingService.instance.listenForRegistration(
        ids.stream,
        authorized: true,
        subscribe: (topic) async => topics.add(topic),
      );
      ids.addError(StateError('registration failed'));
      ids.add('');
      expect(topics, isEmpty);
      ids.add('first');
      ids.add('first');
      expect(topics, ['all_players']);
      ids.add('second');
      expect(topics, ['all_players', 'all_players']);
      expect(MessagingService.instance.state.value.token, 'second');
    },
  );

  test('a failed topic join can retry after the next registration', () async {
    final ids = StreamController<String>(sync: true);
    addTearDown(ids.close);
    var attempts = 0;
    await MessagingService.instance.listenForRegistration(
      ids.stream,
      authorized: true,
      subscribe: (_) async {
        if (++attempts == 1) throw StateError('offline');
      },
    );
    ids.add('first');
    await Future<void>.delayed(Duration.zero);
    ids.add('first');
    expect(attempts, 2);
  });

  test('no topic join when notifications are denied', () async {
    final ids = StreamController<String>(sync: true);
    addTearDown(ids.close);
    final topics = <String>[];
    await MessagingService.instance.listenForRegistration(
      ids.stream,
      authorized: false,
      subscribe: (topic) async => topics.add(topic),
    );
    ids.add('first');
    expect(topics, isEmpty);
  });

  test(
    'normalizeNotificationRoute accepts safe routes and rejects invalid ones',
    () {
      expect(MessagingService.normalizeNotificationRoute('store'), '/store');
      expect(
        MessagingService.normalizeNotificationRoute('/profile'),
        '/profile',
      );
      expect(MessagingService.normalizeNotificationRoute('sudoku'), '/sudoku');
      expect(MessagingService.normalizeNotificationRoute('/snake'), '/snake');
      expect(MessagingService.normalizeNotificationRoute('/chess'), '/chess');
      expect(MessagingService.normalizeNotificationRoute('/memory'), '/memory');
      expect(
        MessagingService.normalizeNotificationRoute('emoji_pop'),
        '/emoji_pop',
      );
      expect(MessagingService.normalizeNotificationRoute('/unknown'), isNull);
      expect(MessagingService.normalizeNotificationRoute(null), isNull);
    },
  );

  testWidgets(
    'MessagingService shows foreground snackbar and opens Store route',
    (tester) async {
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
    },
  );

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
