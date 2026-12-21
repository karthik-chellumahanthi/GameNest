import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../firebase_options.dart';
import '../core/utils/dialog_helper.dart';
import '../games/arcade/catalog.dart';
import '../screens/profile_screen.dart';
import '../screens/store_screen.dart';
import 'remote_config_service.dart';

/// Top-level background/terminated FCM message handler required by FlutterFire.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
}

class MessagingSnapshot {
  const MessagingSnapshot({
    this.initialized = false,
    this.authorized = false,
    this.token,
    this.lastForegroundTitle,
    this.lastOpenedRoute,
  });

  final bool initialized;
  final bool authorized;
  final String? token;
  final String? lastForegroundTitle;
  final String? lastOpenedRoute;

  MessagingSnapshot copyWith({
    bool? initialized,
    bool? authorized,
    String? token,
    String? lastForegroundTitle,
    String? lastOpenedRoute,
  }) {
    return MessagingSnapshot(
      initialized: initialized ?? this.initialized,
      authorized: authorized ?? this.authorized,
      token: token ?? this.token,
      lastForegroundTitle: lastForegroundTitle ?? this.lastForegroundTitle,
      lastOpenedRoute: lastOpenedRoute ?? this.lastOpenedRoute,
    );
  }
}

/// Manages Firebase Cloud Messaging permissions, tokens, topic subscriptions,
/// foreground alerts, and notification tap navigation.
class MessagingService {
  MessagingService._();

  static final MessagingService instance = MessagingService._();

  static const String generalTopic = 'all_players';

  final ValueNotifier<MessagingSnapshot> state =
      ValueNotifier<MessagingSnapshot>(const MessagingSnapshot());

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  Future<void>? _initFuture;
  bool _backgroundHandlerRegistered = false;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  bool get _isWidgetTest => WidgetsBinding.instance.runtimeType
      .toString()
      .endsWith('TestWidgetsFlutterBinding');

  bool get isSupported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !_isWidgetTest &&
      Firebase.apps.isNotEmpty;

  /// Registers the top-level background message handler before `runApp`.
  void registerBackgroundHandler() {
    if (_backgroundHandlerRegistered || !isSupported) return;
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    _backgroundHandlerRegistered = true;
  }

  /// Requests notification permission, obtains an installation ID, subscribes to
  /// [generalTopic], and wires foreground/opened-app message listeners.
  Future<void> initialize() {
    return _initFuture ??= _initializeInternal();
  }

  Future<void> _initializeInternal() async {
    if (!isSupported) {
      state.value = state.value.copyWith(initialized: true);
      return;
    }

    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final authorized =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;

      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen(
        _handleForegroundMessage,
        onError: (_) {},
      );

      await _openedAppSub?.cancel();
      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(
        _handleOpenedMessage,
        onError: (_) {},
      );

      await listenForRegistration(
        messaging.onRegistered,
        authorized: authorized,
        subscribe: messaging.subscribeToTopic,
      );
      // A slow registration must not delay notification tap handling.
      unawaited(
        messaging.register().catchError((Object error) {
          _logMessagingFailure('registration', error);
        }),
      );

      state.value = state.value.copyWith(
        initialized: true,
        authorized: authorized,
      );

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleOpenedMessage(initialMessage);
      }
    } catch (error) {
      _logMessagingFailure('initialization', error);
      state.value = state.value.copyWith(initialized: true);
    }
  }

  @visibleForTesting
  Future<void> listenForRegistration(
    Stream<String> registrations, {
    required bool authorized,
    required Future<void> Function(String) subscribe,
  }) async {
    await _tokenRefreshSub?.cancel();
    String? subscribedId;
    _tokenRefreshSub = registrations.listen((id) async {
      if (id.isEmpty) return;
      state.value = state.value.copyWith(token: id);
      // Auto-init and explicit register() can both report the same ID.
      if (!authorized || subscribedId == id) return;
      subscribedId = id;
      try {
        await subscribe(generalTopic);
        if (kDebugMode) debugPrint('GameNest FCM: subscribed to $generalTopic');
      } catch (error) {
        if (subscribedId == id) subscribedId = null;
        _logMessagingFailure('topic subscription', error);
      }
    }, onError: (Object error) => _logMessagingFailure('registration', error));
  }

  void _logMessagingFailure(String step, Object error) {
    if (!kDebugMode) return;
    // Keep installation IDs and notification payloads out of logs.
    final code = error is FirebaseException ? error.code : error.runtimeType;
    final reason = RegExp(
      r'SERVICE_NOT_AVAILABLE|FIS_AUTH_ERROR|AUTHENTICATION_FAILED|INVALID_SENDER|TOO_MANY_REGISTRATIONS|MISSING_INSTANCEID_SERVICE|API disabled|FCM Registration failed',
    ).firstMatch(error.toString())?.group(0);
    debugPrint(
      'GameNest FCM: $step failed ($code)${reason == null ? '' : ' $reason'}',
    );
  }

  void _handleForegroundMessage(RemoteMessage message) {
    final title =
        message.notification?.title?.trim() ??
        (message.data['title'] as String?)?.trim() ??
        'GameNest';
    final body =
        message.notification?.body?.trim() ??
        (message.data['body'] as String?)?.trim() ??
        '';
    final route = normalizeNotificationRoute(message.data['route']);

    state.value = state.value.copyWith(lastForegroundTitle: title);

    final messenger = scaffoldMessengerKey.currentState;
    if (messenger == null) return;

    final displayText = body.isNotEmpty ? '$title: $body' : title;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(displayText),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        action: route != null
            ? SnackBarAction(
                label: 'Open',
                onPressed: () => _navigateToRoute(route),
              )
            : null,
      ),
    );
  }

  void _handleOpenedMessage(RemoteMessage message) {
    final route = normalizeNotificationRoute(message.data['route']);
    if (route == null) return;
    state.value = state.value.copyWith(lastOpenedRoute: route);
    _navigateToRoute(route);
  }

  void _navigateToRoute(String route) {
    if (RemoteConfigService.instance.state.value.blocksAccess ||
        DialogHelper.rewardInProgress) {
      return;
    }
    final nav = navigatorKey.currentState;
    if (nav == null) return;

    if (route == '/store') {
      nav.push(MaterialPageRoute<void>(builder: (_) => const StoreScreen()));
      return;
    }
    if (route == '/profile') {
      nav.push(MaterialPageRoute<void>(builder: (_) => const ProfileScreen()));
      return;
    }
    if (route == '/fruit_merge' ||
        route == '/tictactoe' ||
        route == '/sudoku' ||
        route == '/ludo' ||
        arcadeGames.any((g) => '/${g.id}' == route)) {
      nav.pushNamed(route);
    }
  }

  /// Normalizes supported notification `route` payloads into canonical app routes.
  @visibleForTesting
  static String? normalizeNotificationRoute(Object? rawRoute) {
    if (rawRoute is! String) return null;
    final trimmed = rawRoute.trim();
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    if (normalized == '/store' ||
        normalized == '/profile' ||
        normalized == '/fruit_merge' ||
        normalized == '/tictactoe' ||
        normalized == '/sudoku' ||
        normalized == '/ludo' ||
        arcadeGames.any((g) => '/${g.id}' == normalized)) {
      return normalized;
    }
    return null;
  }

  @visibleForTesting
  void handleForegroundMessageForTest(RemoteMessage message) =>
      _handleForegroundMessage(message);

  @visibleForTesting
  void handleOpenedMessageForTest(RemoteMessage message) =>
      _handleOpenedMessage(message);

  @visibleForTesting
  void resetForTest() {
    _initFuture = null;
    _backgroundHandlerRegistered = false;
    unawaited(_tokenRefreshSub?.cancel());
    unawaited(_foregroundSub?.cancel());
    unawaited(_openedAppSub?.cancel());
    _tokenRefreshSub = null;
    _foregroundSub = null;
    _openedAppSub = null;
    state.value = const MessagingSnapshot();
  }
}
