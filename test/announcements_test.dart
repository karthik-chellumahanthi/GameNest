import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_nest/screens/home_screen.dart';
import 'package:game_nest/screens/notifications_screen.dart';
import 'package:game_nest/services/announcements_service.dart';
import 'package:game_nest/services/coin_wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AnnouncementsService.instance.resetForTest();
    CoinWallet.instance.resetForTest();
  });

  tearDown(() {
    AnnouncementsService.instance.resetForTest();
    CoinWallet.instance.resetForTest();
  });

  test('AppAnnouncement.fromMap validates active items and safe routes', () {
    final now = DateTime(2026, 12, 28, 12, 0);

    expect(
      AppAnnouncement.fromMap('draft', <String, dynamic>{
        'title': 'Hidden Draft',
        'body': 'Should not appear',
        'active': false,
        'createdAt': now,
      }),
      isNull,
    );

    final valid = AppAnnouncement.fromMap('a1', <String, dynamic>{
      'title': ' Weekend Event ',
      'body': ' Double fun in Sudoku! ',
      'active': true,
      'createdAt': now,
      'route': 'store',
      'actionLabel': ' Open Store ',
    });
    expect(valid, isNotNull);
    expect(valid!.title, 'Weekend Event');
    expect(valid.body, 'Double fun in Sudoku!');
    expect(valid.route, '/store');
    expect(valid.actionLabel, 'Open Store');

    final unsafeRoute = AppAnnouncement.fromMap('a2', <String, dynamic>{
      'title': 'News',
      'body': 'Hello',
      'active': true,
      'createdAt': now,
      'route': 'https://evil.example',
    });
    expect(unsafeRoute, isNotNull);
    expect(unsafeRoute!.route, isNull);

    for (final game in const ['emoji_pop', 'chess', 'memory']) {
      final parsed = AppAnnouncement.fromMap(game, <String, dynamic>{
        'title': 'Play $game',
        'body': 'Try it now!',
        'active': true,
        'createdAt': now,
        'route': game,
      });
      expect(parsed?.route, '/$game');
    }
  });

  test('AnnouncementsService persists read IDs locally without sign-in', () async {
    final service = AnnouncementsService.instance;
    service.debugLoadOverride = () async => [
      AppAnnouncement(
        id: 'n1',
        title: 'First Update',
        body: 'Welcome!',
        createdAt: DateTime(2026, 12, 28, 10, 0),
      ),
      AppAnnouncement(
        id: 'n2',
        title: 'Second Update',
        body: 'New levels!',
        createdAt: DateTime(2026, 12, 28, 11, 0),
      ),
    ];

    await service.initialize();
    expect(service.state.value.unreadCount, 2);

    await service.markRead('n1');
    expect(service.state.value.unreadCount, 1);

    // Reload from SharedPreferences to verify persistence across restarts.
    service.resetForTest();
    service.debugLoadOverride = () async => [
      AppAnnouncement(
        id: 'n1',
        title: 'First Update',
        body: 'Welcome!',
        createdAt: DateTime(2026, 12, 28, 10, 0),
      ),
      AppAnnouncement(
        id: 'n2',
        title: 'Second Update',
        body: 'New levels!',
        createdAt: DateTime(2026, 12, 28, 11, 0),
      ),
    ];
    await service.initialize();
    expect(service.state.value.unreadCount, 1);

    await service.markAllRead();
    expect(service.state.value.unreadCount, 0);
  });

  testWidgets('Home bell shows unread badge, opens inbox, and marks read on compact phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 760);
    addTearDown(tester.view.reset);

    final service = AnnouncementsService.instance;
    service.debugLoadOverride = () async => [
      AppAnnouncement(
        id: 'welcome',
        title: 'Welcome to GameNest',
        body: 'Check out the latest games and store packs.',
        createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
        route: '/store',
        actionLabel: 'Visit Store',
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Notifications (1 unread)'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Notifications (1 unread)'));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(find.text('Welcome to GameNest'), findsOneWidget);
    expect(find.text('Visit Store'), findsOneWidget);

    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    expect(service.state.value.unreadCount, 0);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Notifications'), findsOneWidget);
  });
}

