import 'dart:async';
import 'dart:convert';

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
    int? createdAtSeconds,
    int? createdAtNanoseconds,
    this.route,
    this.actionLabel,
    this.active = true,
  }) : _createdAtSeconds = createdAtSeconds,
       _createdAtNanoseconds = createdAtNanoseconds;

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final int? _createdAtSeconds;
  final int? _createdAtNanoseconds;
  final String? route;
  final String? actionLabel;
  final bool active;

  int get createdAtSeconds =>
      _createdAtSeconds ?? (createdAt.microsecondsSinceEpoch ~/ 1000000);

  int get createdAtNanoseconds =>
      _createdAtNanoseconds ??
      ((createdAt.microsecondsSinceEpoch % 1000000) * 1000);

  Timestamp get firestoreTimestamp =>
      Timestamp(createdAtSeconds, createdAtNanoseconds);

  int compareNewestFirst(AppAnnouncement other) {
    final sec = other.createdAtSeconds.compareTo(createdAtSeconds);
    if (sec != 0) return sec;
    final nano = other.createdAtNanoseconds.compareTo(createdAtNanoseconds);
    if (nano != 0) return nano;
    return other.id.compareTo(id);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'body': body,
    'createdAtSeconds': createdAtSeconds,
    'createdAtNanoseconds': createdAtNanoseconds,
    if (route != null) 'route': route,
    if (actionLabel != null) 'actionLabel': actionLabel,
  };

  static AppAnnouncement? fromJson(Map<String, dynamic>? data) {
    if (data == null) return null;
    final id = data['id'];
    final title = data['title'];
    final body = data['body'];
    final seconds = data['createdAtSeconds'];
    final nanos = data['createdAtNanoseconds'];
    if (id is! String || id.isEmpty) return null;
    if (title is! String || title.trim().isEmpty) return null;
    if (body is! String || body.trim().isEmpty) return null;
    if (seconds is! int || nanos is! int) return null;

    final createdAt = DateTime.fromMicrosecondsSinceEpoch(
      seconds * 1000000 + nanos ~/ 1000,
    );
    final rawAction = data['actionLabel'];
    return AppAnnouncement(
      id: id,
      title: title.trim(),
      body: body.trim(),
      createdAt: createdAt,
      createdAtSeconds: seconds,
      createdAtNanoseconds: nanos,
      route: MessagingService.normalizeNotificationRoute(data['route']),
      actionLabel: rawAction is String && rawAction.trim().isNotEmpty
          ? rawAction.trim()
          : null,
      active: true,
    );
  }

  static AppAnnouncement? fromMap(String id, Map<String, dynamic>? data) {
    if (data == null) return null;
    if (data['active'] != true) return null;

    final rawTitle = data['title'];
    final rawBody = data['body'];
    final title = rawTitle is String ? rawTitle.trim() : '';
    final body = rawBody is String ? rawBody.trim() : '';
    if (title.isEmpty || body.isEmpty) return null;

    final rawCreatedAt = data['createdAt'];
    int? seconds;
    int? nanos;
    DateTime? createdAt;
    if (rawCreatedAt is Timestamp) {
      seconds = rawCreatedAt.seconds;
      nanos = rawCreatedAt.nanoseconds;
      createdAt = rawCreatedAt.toDate();
    } else if (rawCreatedAt is DateTime) {
      createdAt = rawCreatedAt;
    } else if (rawCreatedAt is String) {
      createdAt = DateTime.tryParse(rawCreatedAt);
    }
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
      createdAtSeconds: seconds,
      createdAtNanoseconds: nanos,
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

/// Manages broadcast in-app notifications stored in Firestore `announcements`.
///
/// Received messages are cached permanently in `SharedPreferences` (up to
/// [maxStoredItems]) so subsequent opens only query messages newer than the
/// saved cursor. A fresh device with no history fetches only the single latest
/// active message (`limit = 1`).
class AnnouncementsService {
  AnnouncementsService._();

  static final AnnouncementsService instance = AnnouncementsService._();

  static const String collectionName = 'announcements';
  static const String readIdsPrefKey = 'read_announcement_ids_v1';
  static const String cachedItemsPrefKey = 'cached_announcements_v1';
  static const String lastCursorPrefKey = 'last_announcement_cursor_v1';
  static const int maxItems = 10;
  static const int firstSyncLimit = 1;
  static const int maxStoredItems = 150;
  static const int _maxStoredReadIds = 150;

  final ValueNotifier<AnnouncementsSnapshot> state =
      ValueNotifier<AnnouncementsSnapshot>(const AnnouncementsSnapshot());

  @visibleForTesting
  Future<List<AppAnnouncement>> Function()? debugLoadOverride;

  /// Optional test hook receiving the exact sync cursor (`since == null` on a
  /// fresh device with no history) and batch `limit` (`1` initially, `10` after).
  @visibleForTesting
  Future<List<AppAnnouncement>> Function(Timestamp? since, int limit)?
  debugFetchOverride;

  Future<void>? _initFuture;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  Timestamp? _lastCursor;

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
    final cachedItems = await _loadCachedItems();
    _lastCursor = await _loadLastCursor() ?? _newestTimestamp(cachedItems);

    state.value = state.value.copyWith(
      initialized: true,
      readIds: readIds,
      items: cachedItems,
    );

    if (debugFetchOverride != null || debugLoadOverride != null) {
      await refresh();
      return;
    }
    if (!isSupported) return;

    if (cachedItems.isEmpty) {
      state.value = state.value.copyWith(loading: true, clearError: true);
    }
    await _sub?.cancel();
    _sub = _query(since: _lastCursor).snapshots().listen(
      (snapshot) {
        unawaited(_mergeAndPersist(_parseSnapshot(snapshot)));
      },
      onError: (Object _) {
        state.value = state.value.copyWith(
          loading: false,
          errorMessage: state.value.items.isEmpty
              ? 'Could not load updates right now.'
              : null,
        );
      },
    );
  }

  Future<void> refresh() async {
    final fetchOverride = debugFetchOverride;
    final loadOverride = debugLoadOverride;
    if (fetchOverride != null || loadOverride != null) {
      if (state.value.items.isEmpty) {
        state.value = state.value.copyWith(loading: true, clearError: true);
      }
      try {
        final limit = _lastCursor == null ? firstSyncLimit : maxItems;
        final incoming = fetchOverride != null
            ? await fetchOverride(_lastCursor, limit)
            : await loadOverride!();
        await _mergeAndPersist(incoming);
      } catch (_) {
        state.value = state.value.copyWith(
          loading: false,
          errorMessage: state.value.items.isEmpty
              ? 'Could not load updates right now.'
              : null,
        );
      }
      return;
    }

    if (!isSupported) return;
    if (state.value.items.isEmpty) {
      state.value = state.value.copyWith(loading: true, clearError: true);
    }
    try {
      final snapshot = await _query(
        since: _lastCursor,
      ).get().timeout(const Duration(seconds: 8));
      await _mergeAndPersist(_parseSnapshot(snapshot));
    } catch (_) {
      state.value = state.value.copyWith(
        loading: false,
        errorMessage: state.value.items.isEmpty
            ? 'Could not load updates. Check your connection and retry.'
            : null,
      );
    }
  }

  Query<Map<String, dynamic>> _query({Timestamp? since}) {
    var query = FirebaseFirestore.instance
        .collection(collectionName)
        .where('active', isEqualTo: true);
    if (since != null) {
      query = query.where('createdAt', isGreaterThan: since);
    }
    return query
        .orderBy('createdAt', descending: true)
        .limit(since == null ? firstSyncLimit : maxItems);
  }

  List<AppAnnouncement> _parseSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final items = <AppAnnouncement>[];
    for (final doc in snapshot.docs) {
      final parsed = AppAnnouncement.fromMap(doc.id, doc.data());
      if (parsed != null) items.add(parsed);
    }
    items.sort((a, b) => a.compareNewestFirst(b));
    return items;
  }

  Future<void> _mergeAndPersist(List<AppAnnouncement> incoming) async {
    if (incoming.isEmpty) {
      state.value = state.value.copyWith(loading: false, clearError: true);
      return;
    }

    final merged = <String, AppAnnouncement>{
      for (final item in state.value.items) item.id: item,
    };
    for (final item in incoming) {
      merged[item.id] = item;
    }

    final nextItems = merged.values.toList()
      ..sort((a, b) => a.compareNewestFirst(b));
    final trimmed = nextItems.length > maxStoredItems
        ? nextItems.sublist(0, maxStoredItems)
        : nextItems;

    final nextCursor = _maxTimestamp(
      _lastCursor,
      _newestTimestamp(trimmed),
    );
    final cursorChanged =
        nextCursor != null &&
        (_lastCursor == null || nextCursor.compareTo(_lastCursor!) > 0);
    _lastCursor = nextCursor;

    state.value = state.value.copyWith(
      initialized: true,
      loading: false,
      items: trimmed,
      clearError: true,
    );

    await _saveCachedItems(trimmed);
    if (cursorChanged) {
      await _saveLastCursor(nextCursor);
    }
  }

  Timestamp? _newestTimestamp(List<AppAnnouncement> items) {
    Timestamp? newest;
    for (final item in items) {
      newest = _maxTimestamp(newest, item.firestoreTimestamp);
    }
    return newest;
  }

  Timestamp? _maxTimestamp(Timestamp? a, Timestamp? b) {
    if (a == null) return b;
    if (b == null) return a;
    return a.compareTo(b) >= 0 ? a : b;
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

  Future<List<AppAnnouncement>> _loadCachedItems() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(cachedItemsPrefKey);
      if (raw == null || raw.isEmpty) return const <AppAnnouncement>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <AppAnnouncement>[];
      final items = <AppAnnouncement>[];
      for (final entry in decoded) {
        if (entry is Map) {
          final parsed = AppAnnouncement.fromJson(
            Map<String, dynamic>.from(entry),
          );
          if (parsed != null) items.add(parsed);
        }
      }
      items.sort((a, b) => a.compareNewestFirst(b));
      return items;
    } catch (_) {
      return const <AppAnnouncement>[];
    }
  }

  Future<void> _saveCachedItems(List<AppAnnouncement> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode([for (final item in items) item.toJson()]);
      await prefs.setString(cachedItemsPrefKey, encoded);
    } catch (_) {}
  }

  Future<Timestamp?> _loadLastCursor() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(lastCursorPrefKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final seconds = decoded['s'];
      final nanos = decoded['n'];
      if (seconds is! int || nanos is! int) return null;
      return Timestamp(seconds, nanos);
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveLastCursor(Timestamp cursor) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        lastCursorPrefKey,
        jsonEncode(<String, int>{
          's': cursor.seconds,
          'n': cursor.nanoseconds,
        }),
      );
    } catch (_) {}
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
    debugFetchOverride = null;
    _lastCursor = null;
    unawaited(_sub?.cancel());
    _sub = null;
    state.value = const AnnouncementsSnapshot();
  }
}
