import 'package:cloud_firestore/cloud_firestore.dart';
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

  test(
    'fresh device fetches limit 1, stores permanently, and later syncs only newer messages',
    () async {
      final service = AnnouncementsService.instance;
      final calls = <(Timestamp?, int)>[];

      final firstMsg = AppAnnouncement(
        id: 'm1',
        title: 'Latest Only',
        body: 'First sync fetches just this message.',
        createdAt: DateTime.utc(2026, 12, 29, 10, 0),
        createdAtNanoseconds: 123456000,
      );
      final newerMsg = AppAnnouncement(
        id: 'm2',
        title: 'New Announcement',
        body: 'Fetched incrementally after cursor.',
        createdAt: DateTime.utc(2026, 12, 29, 12, 0),
        createdAtNanoseconds: 654321000,
      );

      // 1) Fresh device: no cursor, must ask for limit 1.
      service.debugFetchOverride = (since, limit) async {
        calls.add((since, limit));
        return [firstMsg];
      };
      await service.initialize();
      expect(calls, [(null, 1)]);
      expect(service.state.value.items.map((e) => e.id).toList(), ['m1']);

      // 2) Next open with 0 new messages: sends exact cursor + limit 10, keeps m1.
      service.resetForTest();
      service.debugFetchOverride = (since, limit) async {
        calls.add((since, limit));
        return const [];
      };
      await service.initialize();
      expect(calls.last.$1, firstMsg.firestoreTimestamp);
      expect(calls.last.$2, 10);
      expect(service.state.value.items.map((e) => e.id).toList(), ['m1']);

      // 3) Next open with 1 new message: merges m2 + keeps m1 permanently.
      service.resetForTest();
      service.debugFetchOverride = (since, limit) async {
        calls.add((since, limit));
        return [newerMsg];
      };
      await service.initialize();
      expect(calls.last.$1, firstMsg.firestoreTimestamp);
      expect(calls.last.$2, 10);
      expect(
        service.state.value.items.map((e) => e.id).toList(),
        ['m2', 'm1'],
      );
      expect(service.state.value.unreadCount, 2);

      // 4) Next open advances cursor to m2's exact timestamp.
      service.resetForTest();
      service.debugFetchOverride = (since, limit) async {
        calls.add((since, limit));
        return const [];
      };
      await service.initialize();
      expect(calls.last.$1, newerMsg.firestoreTimestamp);
      expect(calls.last.$2, 10);
      expect(
        service.state.value.items.map((e) => e.id).toList(),
        ['m2', 'm1'],
      );
    },
  );
}

