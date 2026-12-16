import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'ad_service.dart';

/// Immutable snapshot of Firebase Remote Config flags used across GameNest.
class RemoteConfigSnapshot {
  const RemoteConfigSnapshot({
    this.initialized = false,
    this.adsEnabled = true,
    this.forceUpdate = false,
    this.minBuild = 0,
    this.currentBuild = 0,
    this.minVersion = '1.0.0',
    this.latestVersion = '1.0.0',
    this.maintenanceMode = false,
    this.maintenanceMessage =
        'Server maintenance in progress. Please try again later.',
    this.playstoreUrl =
        'https://play.google.com/store/apps/details?id=com.karthik.gamenest',
    this.currentVersion = '1.0.0',
  });

  final bool initialized;
  final bool adsEnabled;
  final bool forceUpdate;
  final int minBuild;
  final int currentBuild;
  final String minVersion;
  final String latestVersion;
  final bool maintenanceMode;
  final String maintenanceMessage;
  final String playstoreUrl;
  final String currentVersion;

  bool get needsForceUpdate =>
      forceUpdate && (compareSemver(currentVersion, minVersion) < 0 || currentBuild < minBuild);

  bool get blocksAccess => maintenanceMode || needsForceUpdate;

  bool get hasOptionalUpdate =>
      !needsForceUpdate && compareSemver(currentVersion, latestVersion) < 0;

  RemoteConfigSnapshot copyWith({
    bool? initialized,
    bool? adsEnabled,
    bool? forceUpdate,
    int? minBuild,
    int? currentBuild,
    String? minVersion,
    String? latestVersion,
    bool? maintenanceMode,
    String? maintenanceMessage,
    String? playstoreUrl,
    String? currentVersion,
  }) {
    return RemoteConfigSnapshot(
      initialized: initialized ?? this.initialized,
      adsEnabled: adsEnabled ?? this.adsEnabled,
      forceUpdate: forceUpdate ?? this.forceUpdate,
      minBuild: minBuild ?? this.minBuild,
      currentBuild: currentBuild ?? this.currentBuild,
      minVersion: minVersion ?? this.minVersion,
      latestVersion: latestVersion ?? this.latestVersion,
      maintenanceMode: maintenanceMode ?? this.maintenanceMode,
      maintenanceMessage: maintenanceMessage ?? this.maintenanceMessage,
      playstoreUrl: playstoreUrl ?? this.playstoreUrl,
      currentVersion: currentVersion ?? this.currentVersion,
    );
  }

  /// Compares two semantic version strings (ignoring leading `v` and `+build`
  /// suffixes). Returns `< 0` if [a] is older than [b], `0` if equal, `> 0` if newer.
  static int compareSemver(String a, String b) {
    List<int> parseParts(String raw) {
      final clean = raw
          .trim()
          .replaceFirst(RegExp(r'^[vV]'), '')
          .split(RegExp(r'[+\-]'))
          .first;
      if (clean.isEmpty) return const <int>[0];
      return clean
          .split('.')
          .map((part) => int.tryParse(part.trim()) ?? 0)
          .toList(growable: false);
    }

    final partsA = parseParts(a);
    final partsB = parseParts(b);
    final length = partsA.length > partsB.length ? partsA.length : partsB.length;
    for (var i = 0; i < length; i++) {
      final valA = i < partsA.length ? partsA[i] : 0;
      final valB = i < partsB.length ? partsB[i] : 0;
      if (valA != valB) return valA.compareTo(valB);
    }
    return 0;
  }
}

/// Manages Firebase Remote Config defaults, startup fetch/activate, real-time
/// updates, version gating, maintenance mode, and global ad toggling.
class RemoteConfigService {
  RemoteConfigService._();

  static final RemoteConfigService instance = RemoteConfigService._();

  static const String keyAdsEnabled = 'ads_enabled';
  static const String keyForceUpdate = 'force_update';
  static const String keyLatestVersion = 'latest_version';
  static const String keyMaintenanceMessage = 'maintenance_message';
  static const String keyMaintenanceMode = 'maintenance_mode';
  static const String keyMinVersion = 'min_version';
  static const String keyPlaystoreUrl = 'playstore_url';

  static const String defaultPlaystoreUrl =
      'https://play.google.com/store/apps/details?id=com.karthik.gamenest';
  static const String defaultMaintenanceMessage =
      'Server maintenance in progress. Please try again later.';

  final ValueNotifier<RemoteConfigSnapshot> state =
      ValueNotifier<RemoteConfigSnapshot>(const RemoteConfigSnapshot());

  @visibleForTesting
  Future<void> Function()? debugRefreshOverride;

  Future<void>? _initFuture;
  StreamSubscription<RemoteConfigUpdate>? _updateSub;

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
    var currentVersion = '1.0.0';
    if (!_isWidgetTest) {
      try {
        final info = await PackageInfo.fromPlatform();
        state.value = state.value.copyWith(currentBuild: int.tryParse(info.buildNumber) ?? 0);
        if (info.version.trim().isNotEmpty) {
          currentVersion = info.version.trim();
        }
      } catch (_) {}
    }

    if (!isSupported) {
      state.value = state.value.copyWith(
        initialized: true,
        currentVersion: currentVersion,
      );
      AdService.instance.syncRemoteAdsEnabled(state.value.adsEnabled);
      return;
    }

    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 8),
          minimumFetchInterval: kDebugMode
              ? const Duration(minutes: 1)
              : const Duration(hours: 1),
        ),
      );
      await rc.setDefaults(<String, Object>{
        keyAdsEnabled: true,
        keyForceUpdate: false,
        keyLatestVersion: currentVersion,
        keyMaintenanceMessage: defaultMaintenanceMessage,
        keyMaintenanceMode: false,
        keyMinVersion: currentVersion,
        'min_build': 0,
        keyPlaystoreUrl: defaultPlaystoreUrl,
      });

      // Activate cached values right away, then fetch latest within a short timeout.
      await rc.activate().catchError((Object _) => false);
      _applyFromRemoteConfig(rc, currentVersion: currentVersion);

      unawaited(refresh());

      await _updateSub?.cancel();
      _updateSub = rc.onConfigUpdated.listen((_) async {
        try {
          await rc.activate();
          _applyFromRemoteConfig(rc, currentVersion: currentVersion);
        } catch (_) {}
      }, onError: (_) {});
    } catch (_) {
      state.value = state.value.copyWith(
        initialized: true,
        currentVersion: currentVersion,
      );
      AdService.instance.syncRemoteAdsEnabled(state.value.adsEnabled);
    }
  }

  Future<void> refresh() async {
    final override = debugRefreshOverride;
    if (override != null) {
      await override();
      return;
    }
    if (!isSupported) return;
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.fetchAndActivate().timeout(const Duration(seconds: 8));
      _applyFromRemoteConfig(rc, currentVersion: state.value.currentVersion);
    } catch (_) {}
  }

  void _applyFromRemoteConfig(
    FirebaseRemoteConfig rc, {
    required String currentVersion,
  }) {
    final rawMin = rc.getString(keyMinVersion).trim();
    final rawLatest = rc.getString(keyLatestVersion).trim();
    final rawMaintMsg = rc.getString(keyMaintenanceMessage).trim();
    final rawPlayUrl = rc.getString(keyPlaystoreUrl).trim();

    final next = RemoteConfigSnapshot(
      initialized: true,
      adsEnabled: rc.getBool(keyAdsEnabled),
      forceUpdate: rc.getBool(keyForceUpdate),
      minVersion: rawMin.isNotEmpty ? rawMin : currentVersion,
      minBuild: rc.getInt('min_build'),
      currentBuild: state.value.currentBuild,
      latestVersion: rawLatest.isNotEmpty ? rawLatest : currentVersion,
      maintenanceMode: rc.getBool(keyMaintenanceMode),
      maintenanceMessage:
          rawMaintMsg.isNotEmpty ? rawMaintMsg : defaultMaintenanceMessage,
      playstoreUrl: rawPlayUrl.isNotEmpty ? rawPlayUrl : defaultPlaystoreUrl,
      currentVersion: currentVersion,
    );

    state.value = next;
    AdService.instance.syncRemoteAdsEnabled(next.adsEnabled);
  }

  @visibleForTesting
  void setStateForTest(RemoteConfigSnapshot snapshot) {
    state.value = snapshot;
    AdService.instance.syncRemoteAdsEnabled(snapshot.adsEnabled);
  }

  @visibleForTesting
  void resetForTest() {
    debugRefreshOverride = null;
    _initFuture = null;
    unawaited(_updateSub?.cancel());
    _updateSub = null;
    state.value = const RemoteConfigSnapshot();
    AdService.instance.syncRemoteAdsEnabled(true);
  }
}

