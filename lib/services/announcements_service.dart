import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/dialog_helper.dart';
import '../screens/profile_screen.dart';
import '../screens/store_screen.dart';
import 'messaging_service.dart';
import 'remote_config_service.dart';

class AppAnnouncement {
  const AppAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.route,
    this.actionLabel,
    this.active = true,
  });

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? route;
  final String? actionLabel;
  final bool active;

  static AppAnnouncement? fromMap(String id, Map<String, dynamic>? data) {
    if (data == null) return null;
    if (data['active'] != true) return null;

    final rawTitle = data['title'];
    final rawBody = data['body'];
    final title = rawTitle is String ? rawTitle.trim() : '';
    final body = rawBody is String ? rawBody.trim() : '';
    if (title.isEmpty || body.isEmpty) return null;

    final rawCreatedAt = data['createdAt'];
    final DateTime? createdAt = switch (rawCreatedAt) {
      Timestamp ts => ts.toDate(),
      DateTime dt => dt,
      String s => DateTime.tryParse(s),
      _ => null,
    };
    if (createdAt == null) return null;

    final rawAction = data['actionLabel'];
    final actionLabel = rawAction is String && rawAction.trim().isNotEmpty
        ? rawAction.trim()
        : null;

    return AppAnnouncement(
      id: id,
      title: title,
      body: body,
      createdAt: createdAt,
      route: MessagingService.normalizeNotificationRoute(data['route']),
      actionLabel: actionLabel,
      active: true,
    );
  }
}

class AnnouncementsSnapshot {
  const AnnouncementsSnapshot({
    this.initialized = false,
    this.loading = false,
    this.items = const <AppAnnouncement>[],
    this.readIds = const <String>{},
    this.errorMessage,
  });

  final bool initialized;
  final bool loading;
  final List<AppAnnouncement> items;
  final Set<String> readIds;
  final String? errorMessage;

  int get unreadCount =>
      items.where((item) => !readIds.contains(item.id)).length;

  AnnouncementsSnapshot copyWith({
    bool? initialized,
    bool? loading,
    List<AppAnnouncement>? items,
    Set<String>? readIds,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AnnouncementsSnapshot(
      initialized: initialized ?? this.initialized,
      loading: loading ?? this.loading,
      items: items ?? this.items,
      readIds: readIds ?? this.readIds,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages broadcast in-app notifications stored in Firestore `announcements`
/// and tracks read state locally so guests and signed-in players both work.
class AnnouncementsService {
  AnnouncementsService._();

  static final AnnouncementsService instance = AnnouncementsService._();

  static const String collectionName = 'announcements';
  static const String readIdsPrefKey = 'read_announcement_ids_v1';
  static const int maxItems = 30;
  static const int _maxStoredReadIds = 150;

  final ValueNotifier<AnnouncementsSnapshot> state =
      ValueNotifier<AnnouncementsSnapshot>(const AnnouncementsSnapshot());

  @visibleForTesting
  Future<List<AppAnnouncement>> Function()? debugLoadOverride;

  Future<void>? _initFuture;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;

  bool get _isWidgetTest => WidgetsBinding.instance.runtimeType
      .toString()
      .endsWith('TestWidgetsFlutterBinding');

  bool get isSupported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !_isWidgetTest &&
      Firebase.apps.isNotEmpty;

  Future<void> initialize() {
    return _initFuture ??= _initializeInternal();
  }

  Future<void> _initializeInternal() async {
    final readIds = await _loadReadIds();
    state.value = state.value.copyWith(initialized: true, readIds: readIds);

    if (debugLoadOverride != null) {
      await refresh();
      return;
    }
    if (!isSupported) return;

    state.value = state.value.copyWith(loading: true, clearError: true);
    await _sub?.cancel();
    _sub = _query().snapshots().listen(
      (snapshot) {
        final items = _parseSnapshot(snapshot);
        state.value = state.value.copyWith(
          loading: false,
          items: items,
          clearError: true,
        );
      },
      onError: (Object _) {
        state.value = state.value.copyWith(
          loading: false,
          errorMessage: 'Could not load updates right now.',
        );
      },
    );
  }

  Future<void> refresh() async {
    final override = debugLoadOverride;
    if (override != null) {
      state.value = state.value.copyWith(loading: true, clearError: true);
      try {
        final items = await override();
        final readIds = state.value.readIds.isEmpty
            ? await _loadReadIds()
            : state.value.readIds;
        state.value = state.value.copyWith(
          initialized: true,
          loading: false,
          items: items,
          readIds: readIds,
          clearError: true,
        );
      } catch (_) {
        state.value = state.value.copyWith(
          loading: false,
          errorMessage: 'Could not load updates right now.',
        );
      }
      return;
    }

    if (!isSupported) return;
    state.value = state.value.copyWith(loading: true, clearError: true);
    try {
      final snapshot = await _query().get().timeout(const Duration(seconds: 8));
      state.value = state.value.copyWith(
        loading: false,
        items: _parseSnapshot(snapshot),
        clearError: true,
      );
    } catch (_) {
      state.value = state.value.copyWith(
        loading: false,
        errorMessage: 'Could not load updates. Check your connection and retry.',
      );
    }
  }

  Query<Map<String, dynamic>> _query() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .where('active', isEqualTo: true)
        .orderBy('createdAt', descending: true)
        .limit(maxItems);
  }

  List<AppAnnouncement> _parseSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final items = <AppAnnouncement>[];
    for (final doc in snapshot.docs) {
      final parsed = AppAnnouncement.fromMap(doc.id, doc.data());
      if (parsed != null) items.add(parsed);
    }
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  Future<void> markRead(String id) async {
    if (id.isEmpty || state.value.readIds.contains(id)) return;
    final nextRead = <String>{...state.value.readIds, id};
    state.value = state.value.copyWith(readIds: nextRead);
    await _saveReadIds(nextRead);
  }

  Future<void> markAllRead() async {
    final ids = state.value.items.map((item) => item.id).toSet();
    if (ids.isEmpty) return;
    final nextRead = <String>{...state.value.readIds, ...ids};
    if (nextRead.length == state.value.readIds.length) return;
    state.value = state.value.copyWith(readIds: nextRead);
    await _saveReadIds(nextRead);
  }

  void openAnnouncementRoute(BuildContext context, AppAnnouncement item) {
    final route = item.route;
    if (route == null) return;
    if (RemoteConfigService.instance.state.value.blocksAccess ||
        DialogHelper.rewardInProgress) {
      return;
    }
    final nav = Navigator.of(context);
    if (route == '/store') {
      nav.push(MaterialPageRoute<void>(builder: (_) => const StoreScreen()));
      return;
    }
    if (route == '/profile') {
      nav.push(MaterialPageRoute<void>(builder: (_) => const ProfileScreen()));
      return;
    }
    // `item.route` is already validated by MessagingService.normalizeNotificationRoute.
    nav.pushNamed(route);
  }

  Future<Set<String>> _loadReadIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(readIdsPrefKey);
      return saved == null ? <String>{} : saved.toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> _saveReadIds(Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = ids.toList(growable: false);
      final trimmed = list.length > _maxStoredReadIds
          ? list.sublist(list.length - _maxStoredReadIds)
          : list;
      await prefs.setStringList(readIdsPrefKey, trimmed);
    } catch (_) {}
  }

  @visibleForTesting
  void setStateForTest(AnnouncementsSnapshot snapshot) {
    state.value = snapshot;
  }

  @visibleForTesting
  void resetForTest() {
    _initFuture = null;
    debugLoadOverride = null;
    unawaited(_sub?.cancel());
    _sub = null;
    state.value = const AnnouncementsSnapshot();
  }
}

