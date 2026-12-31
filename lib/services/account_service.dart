import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/connectivity_helper.dart';
import '../firebase_options.dart';
import '../models/account_models.dart';
import 'ad_service.dart';

enum GoogleSignInOutcome { signedIn, canceled }

enum AccountDeletionResult { deleted, pending, signedOut }

Future<T> _timeAccountStep<T>(String step, Future<T> Function() run) async {
  if (kReleaseMode) return run();
  final timer = Stopwatch()..start();
  try {
    return await run();
  } finally {
    debugPrint('GameNest sign-in • $step • ${timer.elapsedMilliseconds} ms');
  }
}

enum CoinSpendStatus {
  success,
  notSignedIn,
  offline,
  insufficientBalance,
  error,
}

class PlayPurchaseVerificationResult {
  const PlayPurchaseVerificationResult({
    required this.purchaseId,
    required this.productId,
    required this.granted,
    this.alreadyGranted = false,
    this.restored = false,
    this.balanceAfter,
    this.status,
  });

  final String purchaseId;
  final String productId;
  final bool granted;
  final bool alreadyGranted;
  final bool restored;
  final int? balanceAfter;
  final String? status;
}

class CoinSpendOutcome {
  const CoinSpendOutcome({
    required this.status,
    this.balanceAfter,
    this.message,
  });

  final CoinSpendStatus status;
  final int? balanceAfter;
  final String? message;

  bool get succeeded => status == CoinSpendStatus.success;
}

class AccountSnapshot {
  const AccountSnapshot({
    this.initialized = false,
    this.busy = false,
    this.deletionPending = false,
    this.backendAvailable = false,
    this.signedInUid,
    this.authEmail,
    this.authDisplayName,
    this.profile,
    this.cachedCoinBalance = 0,
    this.passPolicy = PassPolicy.allowAll,
    this.effectivePass = AdFreePassState.empty,
    this.purchases = const <PurchaseRecord>[],
    this.purchasesLoaded = false,
    this.purchasesLoading = false,
    this.hasMorePurchases = false,
    this.purchasesError,
    this.transactions = const <CoinTransactionRecord>[],
    this.transactionsLoaded = false,
    this.transactionsLoading = false,
    this.hasMoreTransactions = false,
    this.transactionsError,
    this.lastError,
  });

  final bool initialized;
  final bool busy;
  final bool deletionPending;
  final bool backendAvailable;
  final String? signedInUid;
  final String? authEmail;
  final String? authDisplayName;
  final UserAccountProfile? profile;
  final PassPolicy passPolicy;
  final AdFreePassState effectivePass;
  final List<PurchaseRecord> purchases;
  final bool purchasesLoaded;
  final bool purchasesLoading;
  final bool hasMorePurchases;
  final String? purchasesError;
  final List<CoinTransactionRecord> transactions;
  final bool transactionsLoaded;
  final bool transactionsLoading;
  final bool hasMoreTransactions;
  final String? transactionsError;
  final String? lastError;

  bool get isSignedIn => signedInUid != null;
  String get accountCode => profile?.accountCode ?? '';
  String? get email => profile?.email ?? authEmail;
  String? get displayName => profile?.displayName ?? authDisplayName;
  final int cachedCoinBalance;
  int get coinBalance => profile?.coinBalance ?? cachedCoinBalance;

  AccountSnapshot copyWith({
    bool? initialized,
    bool? busy,
    bool? deletionPending,
    bool? backendAvailable,
    String? signedInUid,
    bool clearSignedInUid = false,
    String? authEmail,
    bool clearAuthEmail = false,
    String? authDisplayName,
    bool clearAuthDisplayName = false,
    UserAccountProfile? profile,
    bool clearProfile = false,
    int? cachedCoinBalance,
    PassPolicy? passPolicy,
    AdFreePassState? effectivePass,
    List<PurchaseRecord>? purchases,
    bool? purchasesLoaded,
    bool? purchasesLoading,
    bool? hasMorePurchases,
    String? purchasesError,
    bool clearPurchasesError = false,
    List<CoinTransactionRecord>? transactions,
    bool? transactionsLoaded,
    bool? transactionsLoading,
    bool? hasMoreTransactions,
    String? transactionsError,
    bool clearTransactionsError = false,
    String? lastError,
    bool clearError = false,
  }) {
    return AccountSnapshot(
      initialized: initialized ?? this.initialized,
      busy: busy ?? this.busy,
      deletionPending: clearSignedInUid ? false : deletionPending ?? this.deletionPending,
      backendAvailable: backendAvailable ?? this.backendAvailable,
      signedInUid:
          clearSignedInUid ? null : (signedInUid ?? this.signedInUid),
      authEmail: clearAuthEmail ? null : (authEmail ?? this.authEmail),
      authDisplayName: clearAuthDisplayName
          ? null
          : (authDisplayName ?? this.authDisplayName),
      profile: clearProfile ? null : (profile ?? this.profile),
      cachedCoinBalance: clearSignedInUid ? 0 : cachedCoinBalance ?? this.cachedCoinBalance,
      passPolicy: passPolicy ?? this.passPolicy,
      effectivePass: effectivePass ?? this.effectivePass,
      purchases: purchases ?? this.purchases,
      purchasesLoaded: purchasesLoaded ?? this.purchasesLoaded,
      purchasesLoading: purchasesLoading ?? this.purchasesLoading,
      hasMorePurchases: hasMorePurchases ?? this.hasMorePurchases,
      purchasesError: clearPurchasesError
          ? null
          : (purchasesError ?? this.purchasesError),
      transactions: transactions ?? this.transactions,
      transactionsLoaded: transactionsLoaded ?? this.transactionsLoaded,
      transactionsLoading: transactionsLoading ?? this.transactionsLoading,
      hasMoreTransactions: hasMoreTransactions ?? this.hasMoreTransactions,
      transactionsError: clearTransactionsError
          ? null
          : (transactionsError ?? this.transactionsError),
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Manages Firebase Authentication, Firestore profile & lazy history,
/// offline Ad-Free Pass caching, online-only coin operations, and permanent
/// account deletion.
class AccountService {
  AccountService._();

  static final AccountService instance = AccountService._();

  static const String _functionsRegion = 'asia-south1';
  static const String _appVersion = '1.0.0+1';
  static const String _passCacheKey = 'gamenest_pass_cache_v1';
  static const int purchasesPageSize = 10;
  static const int transactionsPageSize = 12;

  final ValueNotifier<AccountSnapshot> state = ValueNotifier<AccountSnapshot>(
    const AccountSnapshot(),
  );

  @visibleForTesting
  Future<void> Function(String email, String password)?
      debugSignInWithEmailOverride;

  @visibleForTesting
  Future<void> Function(String email, String password, String? displayName)?
      debugSignUpWithEmailOverride;

  @visibleForTesting
  Future<void> Function(String email)? debugSendPasswordResetOverride;

  @visibleForTesting
  Future<GoogleSignInOutcome> Function()? debugSignInWithGoogleOverride;

  @visibleForTesting
  Future<void> Function()? debugSignOutOverride;

  @visibleForTesting
  Future<void> Function()? debugRefreshAccountOverride;

  @visibleForTesting
  Future<CoinSpendOutcome> Function({
    required int amount,
    required String gameId,
    required String reason,
  })? debugSpendCoinsOverride;
  @visibleForTesting
  Future<Map<String, dynamic>> Function(Map<String, dynamic>)? debugDebitTransport;

  @visibleForTesting
  Future<Map<String, dynamic>> Function()? debugRequestDeletionOverride;

  @visibleForTesting
  Future<void> Function(String uid, String? password)? debugDeletionReauthOverride;

  @visibleForTesting
  Future<void> Function(String uid)? debugDeletionReloadOverride;

  @visibleForTesting
  Future<PlayPurchaseVerificationResult> Function({
    required String productId,
    required String purchaseToken,
    String? orderId,
  })? debugVerifyPlayPurchaseOverride;

  @visibleForTesting
  Future<void> Function({required bool loadMore})? debugLoadPurchasesOverride;

  @visibleForTesting
  Future<void> Function({required bool loadMore})? debugLoadTransactionsOverride;

  Future<void>? _initFuture;
  Future<void>? _googleInitFuture;
  Future<void>? _provisioningFuture;
  int _sessionGeneration = 0;
  bool _accountSetupFailed = false;
  bool _googleInitialized = false;
  String? _deletingUid;
  Timer? _deletionRetry;
  AppLifecycleListener? _deletionLifecycle;
  Future<AccountDeletionResult?>? _deletionCheck;
  int _retryDelaySeconds = 5;
  Timer? _expiryTimer;

  StreamSubscription<User?>? _authSub;
  SharedPreferences? _storage;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _policySub;
  DocumentSnapshot<Map<String, dynamic>>? _lastPurchaseDoc;
  DocumentSnapshot<Map<String, dynamic>>? _lastTransactionDoc;
  bool _purchasesDirty = false;
  bool _transactionsDirty = false;

  bool get _isWidgetTest => WidgetsBinding.instance.runtimeType
      .toString()
      .endsWith('TestWidgetsFlutterBinding');

  bool get isBackendSupported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !_isWidgetTest &&
      Firebase.apps.isNotEmpty;

  FirebaseFunctions get _functions =>
      FirebaseFunctions.instanceFor(region: _functionsRegion);

  /// Initializes auth listeners and restores offline pass state if signed in.
  Future<void> initialize() {
    return _initFuture ??= _initializeInternal();
  }

  Future<void> _initializeInternal() async {
    if (!isBackendSupported) {
      state.value = state.value.copyWith(
        initialized: true,
        backendAvailable: false,
      );
      return;
    }

    final auth = FirebaseAuth.instance;
    _storage = await SharedPreferences.getInstance();
    final currentUser = auth.currentUser;
    if (currentUser != null) {
      _attachUserSession(currentUser, ensureServer: false);
    } else {
      AdService.instance.syncPassEntitlement(
        pass: AdFreePassState.empty,
        policy: PassPolicy.allowAll,
      );
    }

    _authSub?.cancel();
    _authSub = auth.authStateChanges().listen((user) {
      if (user == null) {
        _detachUserSession();
        unawaited(_clearOfflinePassCache());
        state.value = state.value.copyWith(
          initialized: true,
          backendAvailable: true,
          busy: false,
          clearSignedInUid: true,
          clearAuthEmail: true,
          clearAuthDisplayName: true,
          clearProfile: true,
          effectivePass: AdFreePassState.empty,
          purchases: const <PurchaseRecord>[],
          purchasesLoaded: false,
          purchasesLoading: false,
          hasMorePurchases: false,
          clearPurchasesError: true,
          transactions: const <CoinTransactionRecord>[],
          transactionsLoaded: false,
          transactionsLoading: false,
          hasMoreTransactions: false,
          clearTransactionsError: true,
          clearError: true,
        );
        _syncAdsAndExpiryTimer();
        return;
      }

      if (state.value.signedInUid != user.uid) {
        _attachUserSession(user, ensureServer: false);
      }
    });

    state.value = state.value.copyWith(
      initialized: true,
      backendAvailable: true,
    );
  }

  void _attachUserSession(User user, {required bool ensureServer}) {
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) return;
    if (state.value.signedInUid != user.uid) _stopDeletionChecks();
    _sessionGeneration++;
    _accountSetupFailed = false;
    _provisioningFuture = null;
    _cancelFirestoreListeners();
    _resetHistoryPaginationState();
    if (state.value.signedInUid != user.uid) {
      if (state.value.signedInUid != null) unawaited(_clearOfflinePassCache());
      state.value = AccountSnapshot(initialized: state.value.initialized, signedInUid: user.uid);
      _loadOfflinePassCache(user.uid);
      _syncAdsAndExpiryTimer();
      _restoreDeletionCheck(user.uid);
    }
    state.value = state.value.copyWith(
      backendAvailable: true,
      signedInUid: user.uid,
      authEmail: user.email,
      authDisplayName: user.displayName,
      clearError: true,
    );

    final generation = _sessionGeneration;
    final firestore = FirebaseFirestore.instance;

    _policySub = firestore.doc('appConfig/passPolicy').snapshots().listen(
      (snap) {
        if (generation != _sessionGeneration || (!snap.exists && snap.metadata.isFromCache)) return;
        final policy = snap.exists
            ? PassPolicy.fromMap(snap.data())
            : PassPolicy.allowAll;
        state.value = state.value.copyWith(passPolicy: policy);
        _syncAdsAndExpiryTimer();
        unawaited(_persistOfflinePassCache());
      },
      onError: (_) {},
    );

    _userSub = firestore.collection('users').doc(user.uid).snapshots().listen(
      (snap) {
        if (generation != _sessionGeneration) return;
        if (!snap.exists || snap.data() == null) {
          if (_deletingUid == user.uid) return;
          if (state.value.deletionPending) {
            if (!snap.metadata.isFromCache) unawaited(checkPendingDeletion());
            return;
          }
          // Wait for non-cached confirmation unless explicit sign-in/up requested provisioning.
          if ((ensureServer || !snap.metadata.isFromCache) &&
              _provisioningFuture == null) {
            unawaited(_ensureServerAccountIfOnline());
          }
          return;
        }

        final profile = UserAccountProfile.fromMap(snap.data()!, user.uid);
        state.value = state.value.copyWith(
          profile: profile,
          authEmail: profile.email ?? user.email,
          authDisplayName: profile.displayName ?? user.displayName,
          effectivePass: profile.adFreePass,
          clearError: true,
        );
        _syncAdsAndExpiryTimer();
        unawaited(_persistOfflinePassCache());
      },
      onError: (Object err) {
        if (generation != _sessionGeneration) return;
        state.value = state.value.copyWith(
          lastError: friendlyErrorMessage(err),
        );
      },
    );
  }

  void _detachUserSession() {
    _stopDeletionChecks();
    _sessionGeneration++;
    _accountSetupFailed = false;
    _provisioningFuture = null;
    _cancelFirestoreListeners();
    _resetHistoryPaginationState();
    _expiryTimer?.cancel();
    _expiryTimer = null;
  }

  void _resetHistoryPaginationState() {
    _lastPurchaseDoc = null;
    _lastTransactionDoc = null;
    _purchasesDirty = false;
    _transactionsDirty = false;
  }

  void _cancelFirestoreListeners() {
    unawaited(_userSub?.cancel());
    unawaited(_policySub?.cancel());
    _userSub = null;
    _policySub = null;
  }

  void _syncAdsAndExpiryTimer() {
    final current = state.value;
    AdService.instance.syncPassEntitlement(
      pass: current.effectivePass,
      policy: current.passPolicy,
    );

    _expiryTimer?.cancel();
    _expiryTimer = null;

    if (!isBackendSupported) return;

    final now = DateTime.now();
    final expiresAt = current.effectivePass.nextExpiry(now);
    if (expiresAt != null) {
      _expiryTimer = Timer(expiresAt.difference(now), () {
        // Update Store, Profile and the banner at every grant boundary.
        state.value = state.value.copyWith();
        _syncAdsAndExpiryTimer();
      });
    }
  }

  void _loadOfflinePassCache(String uid) {
    try {
      final raw = _storage?.getString(_passCacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      if (decoded['uid'] != uid) {
        unawaited(_clearOfflinePassCache());
        return;
      }

      final passMap = decoded['pass'];
      final policyMap = decoded['policy'];
      final pass = passMap is Map<String, dynamic>
          ? AdFreePassState.fromMap(passMap)
          : AdFreePassState.empty;
      final policy = policyMap is Map<String, dynamic>
          ? PassPolicy.fromMap(policyMap)
          : PassPolicy.allowAll;

      state.value = state.value.copyWith(
        cachedCoinBalance: decoded['coinBalance'] is int ? decoded['coinBalance'] as int : 0,
        effectivePass: pass,
        passPolicy: policy,
      );
      _syncAdsAndExpiryTimer();
    } catch (_) {
      // Ignore corrupt cache cleanly; live Firestore listener will repopulate.
    }
  }

  Future<void> _persistOfflinePassCache() async {
    final current = state.value;
    final uid = current.signedInUid;
    if (uid == null) return;
    try {
      final payload = jsonEncode({
        'uid': uid,
        'coinBalance': current.coinBalance,
        'pass': current.effectivePass.toJson(),
        'policy': current.passPolicy.toJson(),
      });
      await _storage?.setString(_passCacheKey, payload);
    } catch (_) {}
  }

  Future<void> _clearOfflinePassCache() async {
    try {
      await _storage?.remove(_passCacheKey);
    } catch (_) {}
  }

  Future<void> _ensureGoogleInitialized() {
    if (_googleInitialized) return Future.value();
    return _googleInitFuture ??= GoogleSignIn.instance
        .initialize(serverClientId: DefaultFirebaseOptions.webClientId)
        .then((_) {
          _googleInitialized = true;
        })
        .whenComplete(() {
          _googleInitFuture = null;
        });
  }

  Future<void> _ensureServerAccountIfOnline() async {
    if (!isBackendSupported) return;
    final generation = _sessionGeneration;
    if (!await ConnectivityHelper.hasInternet() || generation != _sessionGeneration) return;
    await loadAccountDetails();
  }

  Future<void> _ensureServerAccount() {
    final existing = _provisioningFuture;
    if (existing != null) return existing;
    if (!isBackendSupported) return Future.value();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Future.value();

    final future = _runEnsureServerAccount(user, _sessionGeneration);
    _provisioningFuture = future;
    return future.whenComplete(() {
      if (identical(_provisioningFuture, future)) {
        _provisioningFuture = null;
      }
    });
  }

  Future<void> _runEnsureServerAccount(User user, int generation) async {
    await _timeAccountStep('account setup', () => _functions
        .httpsCallable('ensureUserAccount')
        .call<Map<String, dynamic>>(<String, dynamic>{
          'appVersion': _appVersion,
        })
        .timeout(const Duration(seconds: 15)));

    if (generation == _sessionGeneration && state.value.profile == null) {
      await _timeAccountStep('profile read', () => _fetchUserProfileDoc(user));
    }
  }

  Future<void> _fetchUserProfileDoc(User user, {bool serverOnly = false}) async {
    final generation = _sessionGeneration;
    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get(GetOptions(source: serverOnly ? Source.server : Source.serverAndCache))
        .timeout(const Duration(seconds: 12));
    if (serverOnly && !userDoc.exists) {
      throw StateError('Could not confirm your account. Refresh and try again.');
    }
    if (generation == _sessionGeneration && state.value.signedInUid == user.uid && userDoc.exists && userDoc.data() != null) {
      final profile = UserAccountProfile.fromMap(userDoc.data()!, user.uid);
      state.value = state.value.copyWith(
        profile: profile,
        authEmail: profile.email ?? user.email,
        authDisplayName: profile.displayName ?? user.displayName,
        effectivePass: profile.adFreePass,
        clearError: true,
      );
      _syncAdsAndExpiryTimer();
      unawaited(_persistOfflinePassCache());
    }
  }

  Future<void> refreshPassBeforeCheckout(String uid) async {
    if (!isBackendSupported) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != uid) {
      throw StateError('Sign in again before starting checkout.');
    }
    await _fetchUserProfileDoc(user, serverOnly: true);
  }

  void _finishAuthentication(User user) {
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw StateError('Your account changed. Please sign in again.');
    }
    if (state.value.signedInUid != user.uid || _userSub == null) {
      _attachUserSession(user, ensureServer: true);
    }
    unawaited(loadAccountDetails());
  }

  Future<bool> loadAccountDetails() async {
    if (state.value.deletionPending) {
      await checkPendingDeletion();
      if (state.value.deletionPending || !state.value.isSignedIn) return false;
    }
    final generation = _sessionGeneration;
    try {
      await _ensureServerAccount();
      if (generation != _sessionGeneration) return false;
      if (state.value.profile == null) {
        throw StateError('Account details are unavailable. Please try again.');
      }
      if (_accountSetupFailed) {
        _accountSetupFailed = false;
        state.value = state.value.copyWith(clearError: true);
      }
      return true;
    } catch (err) {
      if (generation == _sessionGeneration) {
        _accountSetupFailed = true;
        state.value = state.value.copyWith(lastError: friendlyErrorMessage(err));
      }
      return false;
    }
  }

  bool get accountDetailsPending =>
      _accountSetupFailed || _provisioningFuture != null || state.value.profile == null;

  bool get accountSetupFailed => _accountSetupFailed;

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final override = debugSignInWithEmailOverride;
    if (override != null) {
      await override(email.trim(), password);
      return;
    }
    if (!isBackendSupported) {
      throw StateError('Firebase backend is unavailable in this runtime.');
    }

    state.value = state.value.copyWith(busy: true, clearError: true);
    try {
      final cred = await _timeAccountStep('email authentication', () => FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      ));
      if (cred.user != null) {
        _finishAuthentication(cred.user!);
      }
    } catch (err) {
      state.value = state.value.copyWith(lastError: friendlyErrorMessage(err));
      rethrow;
    } finally {
      state.value = state.value.copyWith(busy: false);
    }
  }

  Future<void> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final override = debugSignUpWithEmailOverride;
    if (override != null) {
      await override(email.trim(), password, displayName?.trim());
      return;
    }
    if (!isBackendSupported) {
      throw StateError('Firebase backend is unavailable in this runtime.');
    }

    state.value = state.value.copyWith(busy: true, clearError: true);
    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final cleanName = displayName?.trim();
      if (cred.user != null && cleanName != null && cleanName.isNotEmpty) {
        await cred.user!.updateDisplayName(cleanName);
        await cred.user!.reload();
      }
      if (cred.user != null) {
        _finishAuthentication(cred.user!);
      }
    } catch (err) {
      state.value = state.value.copyWith(lastError: friendlyErrorMessage(err));
      rethrow;
    } finally {
      state.value = state.value.copyWith(busy: false);
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final override = debugSendPasswordResetOverride;
    if (override != null) {
      await override(email.trim());
      return;
    }
    if (!isBackendSupported) {
      throw StateError('Firebase backend is unavailable in this runtime.');
    }

    await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
  }

  Future<GoogleSignInOutcome> signInWithGoogle() async {
    final override = debugSignInWithGoogleOverride;
    if (override != null) return override();

    if (!isBackendSupported) {
      throw StateError('Firebase backend is unavailable in this runtime.');
    }

    state.value = state.value.copyWith(busy: true, clearError: true);
    try {
      await _ensureGoogleInitialized();
      final googleUser = await _timeAccountStep('Google account selection', () => GoogleSignIn.instance.authenticate());
      final idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw StateError('Google sign-in did not return an ID token.');
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final cred = await _timeAccountStep('Firebase Google authentication', () => FirebaseAuth.instance.signInWithCredential(credential));
      if (cred.user != null) {
        _finishAuthentication(cred.user!);
      }
      return GoogleSignInOutcome.signedIn;
    } on GoogleSignInException catch (err) {
      if (kDebugMode) {
        debugPrint(
          'Google sign-in exception (${err.code.name}): ${err.description ?? ''} ${err.details ?? ''}',
        );
      }
      if (err.code == GoogleSignInExceptionCode.canceled &&
          isUserCanceledGoogleSignIn(err)) {
        return GoogleSignInOutcome.canceled;
      }
      state.value = state.value.copyWith(lastError: friendlyErrorMessage(err));
      rethrow;
    } catch (err) {
      state.value = state.value.copyWith(lastError: friendlyErrorMessage(err));
      rethrow;
    } finally {
      state.value = state.value.copyWith(busy: false);
    }
  }

  Future<void> signOut() async {
    final override = debugSignOutOverride;
    if (override != null) {
      await override();
      return;
    }

    final uid = state.value.signedInUid;
    _detachUserSession();
    final generation = _sessionGeneration;
    state.value = AccountSnapshot(initialized: state.value.initialized, backendAvailable: state.value.backendAvailable);
    _syncAdsAndExpiryTimer();
    await _clearOfflinePassCache();

    if (isBackendSupported && generation == _sessionGeneration &&
        FirebaseAuth.instance.currentUser?.uid == uid) {
      if (_googleInitialized) {
        await GoogleSignIn.instance.signOut().catchError((Object _) {});
      }
      if (generation == _sessionGeneration &&
          FirebaseAuth.instance.currentUser?.uid == uid) {
        await FirebaseAuth.instance.signOut();
      }
    }
  }

  Future<void> refreshAccount({bool includeHistory = false}) async {
    final override = debugRefreshAccountOverride;
    if (override != null) {
      await override();
      if (includeHistory) {
        _purchasesDirty = true;
        _transactionsDirty = true;
        await Future.wait([
          loadPurchases(forceRefresh: true),
          loadTransactions(forceRefresh: true),
        ]);
      }
      return;
    }
    if (!isBackendSupported || !state.value.isSignedIn) return;
    final generation = _sessionGeneration;
    state.value = state.value.copyWith(busy: true, clearError: true);
    try {
      if (!await loadAccountDetails() || generation != _sessionGeneration) return;
      _purchasesDirty = true;
      _transactionsDirty = true;
      if (includeHistory) {
        await Future.wait([
          loadPurchases(forceRefresh: true),
          loadTransactions(forceRefresh: true),
        ]);
      }
    } catch (err) {
      if (generation == _sessionGeneration) {
        state.value = state.value.copyWith(lastError: friendlyErrorMessage(err));
      }
    } finally {
      if (generation == _sessionGeneration) {
        state.value = state.value.copyWith(busy: false);
      }
    }
  }

  /// Lazily loads page 1 of purchases & coin transactions when a history view
  /// (such as Profile) opens, instead of syncing full history on app launch.
  Future<void> ensureHistoryLoaded() async {
    final current = state.value;
    if (!current.isSignedIn) return;
    final needPurchases =
        (!current.purchasesLoaded || _purchasesDirty) &&
        !current.purchasesLoading;
    final needTransactions =
        (!current.transactionsLoaded || _transactionsDirty) &&
        !current.transactionsLoading;
    if (!needPurchases && !needTransactions) return;
    await Future.wait([
      if (needPurchases) loadPurchases(forceRefresh: _purchasesDirty),
      if (needTransactions) loadTransactions(forceRefresh: _transactionsDirty),
    ]);
  }

  Future<void> loadPurchases({
    bool forceRefresh = false,
    bool loadMore = false,
  }) async {
    if (loadMore && !state.value.hasMorePurchases) return;
    await _loadHistorySection(
      subcollection: 'purchases',
      pageSize: purchasesPageSize,
      loadMore: loadMore,
      forceRefresh: forceRefresh,
      override: debugLoadPurchasesOverride,
      isAlreadyLoaded: () => state.value.purchasesLoaded && !_purchasesDirty,
      isLoading: () => state.value.purchasesLoading,
      getCursor: () => _lastPurchaseDoc,
      setCursor: (doc) => _lastPurchaseDoc = doc,
      clearDirty: () => _purchasesDirty = false,
      setLoadingState: ({required bool loading, String? error, bool clearError = false}) {
        state.value = state.value.copyWith(
          purchasesLoading: loading,
          purchasesError: error,
          clearPurchasesError: clearError,
        );
      },
      applyDocs: (docs, {required bool append, required bool hasMore}) {
        final mapped = docs
            .map((doc) => PurchaseRecord.fromMap(doc.data(), doc.id))
            .toList(growable: false);
        final items = append
            ? _mergeUnique(state.value.purchases, mapped, (e) => e.purchaseId)
            : mapped;
        state.value = state.value.copyWith(
          purchases: items,
          purchasesLoaded: true,
          purchasesLoading: false,
          hasMorePurchases: hasMore,
          clearPurchasesError: true,
        );
      },
    );
  }

  Future<void> loadMorePurchases() => loadPurchases(loadMore: true);

  Future<void> loadTransactions({
    bool forceRefresh = false,
    bool loadMore = false,
  }) async {
    if (loadMore && !state.value.hasMoreTransactions) return;
    await _loadHistorySection(
      subcollection: 'coinTransactions',
      pageSize: transactionsPageSize,
      loadMore: loadMore,
      forceRefresh: forceRefresh,
      override: debugLoadTransactionsOverride,
      isAlreadyLoaded: () => state.value.transactionsLoaded && !_transactionsDirty,
      isLoading: () => state.value.transactionsLoading,
      getCursor: () => _lastTransactionDoc,
      setCursor: (doc) => _lastTransactionDoc = doc,
      clearDirty: () => _transactionsDirty = false,
      setLoadingState: ({required bool loading, String? error, bool clearError = false}) {
        state.value = state.value.copyWith(
          transactionsLoading: loading,
          transactionsError: error,
          clearTransactionsError: clearError,
        );
      },
      applyDocs: (docs, {required bool append, required bool hasMore}) {
        final mapped = docs
            .map((doc) => CoinTransactionRecord.fromMap(doc.data(), doc.id))
            .toList(growable: false);
        final items = append
            ? _mergeUnique(state.value.transactions, mapped, (e) => e.txId)
            : mapped;
        state.value = state.value.copyWith(
          transactions: items,
          transactionsLoaded: true,
          transactionsLoading: false,
          hasMoreTransactions: hasMore,
          clearTransactionsError: true,
        );
      },
    );
  }

  Future<void> loadMoreTransactions() => loadTransactions(loadMore: true);

  List<T> _mergeUnique<T>(
    List<T> existing,
    List<T> incoming,
    String Function(T item) idOf,
  ) {
    final seen = existing.map(idOf).toSet();
    final merged = List<T>.of(existing);
    for (final item in incoming) {
      if (seen.add(idOf(item))) merged.add(item);
    }
    return List<T>.unmodifiable(merged);
  }

  Future<void> _loadHistorySection({
    required String subcollection,
    required int pageSize,
    required bool loadMore,
    required bool forceRefresh,
    required Future<void> Function({required bool loadMore})? override,
    required bool Function() isAlreadyLoaded,
    required bool Function() isLoading,
    required DocumentSnapshot<Map<String, dynamic>>? Function() getCursor,
    required void Function(DocumentSnapshot<Map<String, dynamic>>? doc) setCursor,
    required VoidCallback clearDirty,
    required void Function({
      required bool loading,
      String? error,
      bool clearError,
    }) setLoadingState,
    required void Function(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
      required bool append,
      required bool hasMore,
    }) applyDocs,
  }) async {
    final uid = state.value.signedInUid;
    if (uid == null || isLoading()) return;
    if (!loadMore && !forceRefresh && isAlreadyLoaded()) return;

    if (override != null) {
      setLoadingState(loading: true, clearError: true);
      try {
        await override(loadMore: loadMore);
        if (state.value.signedInUid != uid) return;
        clearDirty();
      } catch (err) {
        if (state.value.signedInUid != uid) return;
        setLoadingState(loading: false, error: friendlyErrorMessage(err));
        return;
      }
      if (state.value.signedInUid == uid) {
        setLoadingState(loading: false);
      }
      return;
    }

    if (!isBackendSupported) return;

    final cursor = loadMore ? getCursor() : null;
    if (loadMore && cursor == null) return;

    setLoadingState(loading: true, clearError: true);
    try {
      final online = await ConnectivityHelper.hasInternet();
      if (state.value.signedInUid != uid) return;
      if (!online) {
        setLoadingState(
          loading: false,
          error: 'Connect to the internet to load history.',
        );
        return;
      }

      Query<Map<String, dynamic>> query = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection(subcollection)
          .orderBy('createdAt', descending: true);
      if (cursor != null) {
        query = query.startAfterDocument(cursor);
      }
      final snap = await query
          .limit(pageSize)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 12));
      if (state.value.signedInUid != uid) return;

      if (!loadMore) {
        setCursor(snap.docs.isEmpty ? null : snap.docs.last);
      } else if (snap.docs.isNotEmpty) {
        setCursor(snap.docs.last);
      }
      clearDirty();
      applyDocs(
        snap.docs,
        append: loadMore,
        hasMore: snap.docs.length == pageSize,
      );
    } catch (err) {
      if (state.value.signedInUid != uid) return;
      setLoadingState(loading: false, error: friendlyErrorMessage(err));
    }
  }

  Future<CoinSpendOutcome> spendCoins({
    int amount = 5,
    required String gameId,
    required String reason,
  }) async {
    final override = debugSpendCoinsOverride;
    if (override != null) {
      return override(amount: amount, gameId: gameId, reason: reason);
    }

    final current = state.value;
    final generation = _sessionGeneration;
    bool sameSession() =>
        generation == _sessionGeneration &&
        state.value.signedInUid == current.signedInUid;
    if (!current.isSignedIn) {
      return const CoinSpendOutcome(
        status: CoinSpendStatus.notSignedIn,
        message: 'Sign in or create an account to use virtual coins.',
      );
    }
    if (!await ConnectivityHelper.hasInternet()) {
      return const CoinSpendOutcome(
        status: CoinSpendStatus.offline,
        message: 'Connect to the internet to spend coins.',
      );
    }
    if (!sameSession()) {
      return const CoinSpendOutcome(status: CoinSpendStatus.notSignedIn);
    }
    if (!isBackendSupported && debugDebitTransport == null) {
      return const CoinSpendOutcome(
        status: CoinSpendStatus.error,
        message: 'Firebase backend is unavailable.',
      );
    }

    final key = 'pending_reward_${jsonEncode([current.signedInUid, gameId, reason])}';
    if (!_pendingSpendCalls.add(key)) {
      return const CoinSpendOutcome(status: CoinSpendStatus.error, message: 'Reward already processing.');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final requestId = prefs.getString(key) ??
          'sp_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(99999)}';
      if (!await prefs.setString(key, requestId)) throw StateError('Could not save reward request.');
      if (!sameSession()) {
        return const CoinSpendOutcome(status: CoinSpendStatus.notSignedIn);
      }
      final payload = <String, dynamic>{
            'amount': amount,
            'gameId': gameId,
            'reason': reason,
            'requestId': requestId,
      };
      final transport = debugDebitTransport;
      final data = transport != null ? await transport(payload) :
          (await _functions.httpsCallable('spendCoins').call<Map<String, dynamic>>(payload)).data;
      // A late response must neither credit a new session nor lose the original
      // user's idempotency key if the debit already reached the ledger.
      if (!sameSession()) {
        return const CoinSpendOutcome(status: CoinSpendStatus.notSignedIn);
      }
      final balanceAfter = (data['balanceAfter'] as num?)?.toInt();
      if (!await prefs.remove(key)) throw StateError('Could not finalize reward request.');
      if (!sameSession()) {
        await prefs.setString(key, requestId);
        return const CoinSpendOutcome(status: CoinSpendStatus.notSignedIn);
      }
      if (balanceAfter != null) {
        _applyOptimisticCoinBalance(balanceAfter, deltaSpent: data['deduplicated'] == true ? 0 : amount);
      }
      _transactionsDirty = true;
      return CoinSpendOutcome(
        status: CoinSpendStatus.success,
        balanceAfter: balanceAfter,
      );
    } on FirebaseFunctionsException catch (err) {
      if (err.code == 'failed-precondition') {
        return CoinSpendOutcome(
          status: CoinSpendStatus.insufficientBalance,
          message: err.message,
        );
      }
      if (err.code == 'unavailable' || err.code == 'deadline-exceeded') {
        return const CoinSpendOutcome(
          status: CoinSpendStatus.offline,
          message: 'Connect to the internet to spend coins.',
        );
      }
      return CoinSpendOutcome(
        status: CoinSpendStatus.error,
        message: friendlyErrorMessage(err),
      );
    } catch (err) {
      return CoinSpendOutcome(
        status: CoinSpendStatus.error,
        message: friendlyErrorMessage(err),
      );
    } finally {
      _pendingSpendCalls.remove(key);
    }
  }

  final _pendingSpendCalls = <String>{};

  void _applyOptimisticCoinBalance(
    int balanceAfter, {
    required int deltaSpent,
  }) {
    final existing = state.value.profile;
    if (existing == null) {
      state.value = state.value.copyWith(cachedCoinBalance: balanceAfter);
      unawaited(_persistOfflinePassCache());
      return;
    }
    state.value = state.value.copyWith(
      profile: UserAccountProfile(
        uid: existing.uid,
        accountCode: existing.accountCode,
        email: existing.email,
        displayName: existing.displayName,
        authProvider: existing.authProvider,
        createdAt: existing.createdAt,
        lastLoginAt: existing.lastLoginAt,
        coinBalance: balanceAfter,
        totalCoinsPurchased: existing.totalCoinsPurchased,
        totalCoinsSpent: existing.totalCoinsSpent + deltaSpent,
        adFreePass: existing.adFreePass,
      ),
    );
    unawaited(_persistOfflinePassCache());
  }

  bool get deletionUsesGoogle {
    if (!isBackendSupported) return state.value.profile?.authProvider == 'google';
    return FirebaseAuth.instance.currentUser?.providerData.any(
      (provider) => provider.providerId == 'google.com',
    ) ?? false;
  }

  Future<void> _reauthenticateForDeletion(String uid, String? password) async {
    final google = deletionUsesGoogle;
    if (!google && (password == null || password.isEmpty)) {
      throw StateError('Enter your current password to verify your account.');
    }
    final override = debugDeletionReauthOverride;
    if (override != null) return override(uid, google ? null : password);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != uid) {
      throw StateError('Return to Profile and check the signed-in account.');
    }
    final AuthCredential credential;
    if (google) {
      await _ensureGoogleInitialized();
      final GoogleSignInAccount selected;
      try {
        selected = await GoogleSignIn.instance.authenticate();
      } on GoogleSignInException catch (error) {
        if (isUserCanceledGoogleSignIn(error)) {
          throw StateError('Verification canceled. Your account is unchanged.');
        }
        rethrow;
      }
      if (!user.providerData.any((provider) =>
          provider.providerId == 'google.com' && provider.uid == selected.id)) {
        throw StateError('Choose the Google account linked to this GameNest profile.');
      }
      final token = selected.authentication.idToken;
      if (token == null || token.isEmpty) {
        throw StateError('Google could not verify your account. Please try again.');
      }
      credential = GoogleAuthProvider.credential(idToken: token);
    } else {
      final email = user.email;
      if (email == null || !user.providerData.any((p) => p.providerId == 'password')) {
        throw StateError('Sign in again to verify your account.');
      }
      credential = EmailAuthProvider.credential(email: email, password: password!);
    }
    // Reauthenticate the current user without signing into a different profile.
    final verified = await user.reauthenticateWithCredential(credential);
    if (verified.user?.uid != uid || FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Account changed during verification. Start again from Profile.');
    }
    // Make the new Firebase auth_time available to the callable immediately.
    await user.getIdToken(true);
  }

  // Only a timestamp is persisted. A restart may check the original UID,
  // but it must never repeat the destructive request or reuse credentials.
  String _deletionKey(String uid) => 'gamenest_pending_deletion_v1_$uid';

  void _stopDeletionChecks() {
    _deletionRetry?.cancel();
    _deletionRetry = null;
    _deletionLifecycle?.dispose();
    _deletionLifecycle = null;
    _deletionCheck = null;
    _retryDelaySeconds = 5;
    final uid = state.value.signedInUid;
    if (uid != null) unawaited(_forgetDeletion(uid));
  }

  Future<void> _forgetDeletion(String uid) async {
    try {
      final key = _deletionKey(uid);
      if (_storage?.containsKey(key) == true) await _storage!.remove(key);
    } catch (_) {
      // A stale marker can only cause a read-only check on next launch.
    }
  }

  void _restoreDeletionCheck(String uid) {
    if (_storage?.getInt(_deletionKey(uid)) == null) return;
    _beginDeletionCheck();
    unawaited(checkPendingDeletion());
  }

  void _beginDeletionCheck() {
    state.value = state.value.copyWith(deletionPending: true);
    _deletionLifecycle ??= AppLifecycleListener(
      onResume: () => unawaited(checkPendingDeletion()),
      onPause: () => _deletionRetry?.cancel(),
    );
  }

  /// A null result means Firebase still has the account after the callable
  /// had time to finish. No failed network request proves deletion.
  Future<AccountDeletionResult?> checkPendingDeletion() {
    final account = state.value;
    final uid = account.signedInUid;
    if (!account.deletionPending || uid == null) return Future.value();
    final existing = _deletionCheck;
    if (existing != null) return existing;
    _deletionRetry?.cancel();
    final generation = _sessionGeneration;
    final check = _reloadDeletionStatus(uid, generation);
    _deletionCheck = check;
    return check.whenComplete(() {
      if (identical(_deletionCheck, check)) _deletionCheck = null;
    });
  }

  Future<AccountDeletionResult?> _reloadDeletionStatus(String uid, int generation) async {
    final reload = debugDeletionReloadOverride;
    bool sameUser() => generation == _sessionGeneration &&
        state.value.signedInUid == uid &&
        (reload != null || FirebaseAuth.instance.currentUser?.uid == uid);
    try {
      if (await ConnectivityHelper.hasInternet() && sameUser()) {
        await (reload != null ? reload(uid) : FirebaseAuth.instance.currentUser!.reload())
            .timeout(const Duration(seconds: 8));
        if (!sameUser()) return AccountDeletionResult.signedOut;
        // A lost response may precede the server's first write. Do not
        // discard the marker on a successful reload during that interval.
        final started = _storage?.getInt(_deletionKey(uid)) ?? 0;
        final age = DateTime.now().millisecondsSinceEpoch - started;
        if (age >= const Duration(minutes: 1).inMilliseconds || age < 0) {
          _stopDeletionChecks();
          state.value = state.value.copyWith(deletionPending: false);
          return null;
        }
      }
    } on FirebaseAuthException catch (error) {
      final deleted = error.code == 'user-not-found';
      if (deleted || error.code == 'user-token-expired' ||
          error.code == 'invalid-user-token' || error.code == 'user-disabled') {
        // Android may have already signed out during reload. Never sign out
        // a replacement session, or equate expired credentials with deletion.
        if (generation == _sessionGeneration && state.value.signedInUid == uid &&
            (sameUser() || FirebaseAuth.instance.currentUser == null)) {
          await signOut();
        }
        return deleted && !state.value.isSignedIn
            ? AccountDeletionResult.deleted
            : AccountDeletionResult.signedOut;
      }
    } on Exception {
      // Timeout or transport failure. Keep the original session and marker.
    }
    if (!sameUser()) return AccountDeletionResult.signedOut;
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      return AccountDeletionResult.pending;
    }
    _deletionRetry = Timer(Duration(seconds: _retryDelaySeconds), () {
      unawaited(checkPendingDeletion());
    });
    _retryDelaySeconds = min(_retryDelaySeconds * 2, 120);
    return AccountDeletionResult.pending;
  }

  Future<AccountDeletionResult> requestAccountDeletion({
    required String expectedUid,
    String? password,
    bool Function()? stillConfirmed,
  }) async {
    final override = debugRequestDeletionOverride;
    if (override == null && !isBackendSupported) {
      throw StateError('Firebase backend is unavailable in this runtime.');
    }
    final uid = state.value.signedInUid;
    if (uid == null || uid != expectedUid) {
      throw StateError('Return to Profile and check the signed-in account.');
    }
    final generation = _sessionGeneration;
    bool sameSession() => generation == _sessionGeneration &&
        state.value.signedInUid == uid &&
        (override != null || FirebaseAuth.instance.currentUser?.uid == uid);
    if (!await ConnectivityHelper.hasInternet()) {
      throw StateError('Connect to the internet to delete your account.');
    }
    if (!sameSession() || _deletingUid != null || state.value.deletionPending ||
        stillConfirmed?.call() == false) {
      throw StateError('Return to Profile and check the signed-in account.');
    }
    _deletingUid = uid;
    state.value = state.value.copyWith(busy: true, clearError: true);
    try {
      await _reauthenticateForDeletion(uid, password);
      if (!sameSession() || stillConfirmed?.call() == false) {
        throw StateError('Verification interrupted. Start again from Profile.');
      }
      _storage ??= await SharedPreferences.getInstance();
      if (!sameSession() || stillConfirmed?.call() == false) {
        throw StateError('Verification interrupted. Start again from Profile.');
      }
      final saved = await _storage!.setInt(
        _deletionKey(uid), DateTime.now().millisecondsSinceEpoch,
      );
      if (!saved || !sameSession() || stillConfirmed?.call() == false) {
        await _forgetDeletion(uid);
        throw StateError('Could not start deletion. Try again from Profile.');
      }
      final Map<String, dynamic> data;
      try {
        data = override != null
            ? await override()
            : (await _functions
                  .httpsCallable('requestAccountDeletion')
                  .call<Map<String, dynamic>>(<String, dynamic>{
                    'confirmationPhrase': 'delete',
                    'acknowledgedPermanentLoss': true,
                    'expectedUid': uid,
                  })).data;
      } catch (error) {
        if (!sameSession()) return AccountDeletionResult.signedOut;
        if (error is FirebaseFunctionsException && const {
          'unauthenticated', 'permission-denied', 'invalid-argument', 'not-found',
        }.contains(error.code)) {
          await _forgetDeletion(uid);
          rethrow;
        }
        _beginDeletionCheck();
        return await checkPendingDeletion() ?? (throw StateError(
          'Your account still exists. Start again from Profile to delete it.',
        ));
      }
      if (data['deleted'] != true) {
        await _forgetDeletion(uid);
        throw StateError('Account deletion could not be confirmed. Please retry.');
      }
      if (!sameSession() && state.value.isSignedIn) {
        return AccountDeletionResult.signedOut;
      }
      if (sameSession()) await signOut();
      return AccountDeletionResult.deleted;
    } catch (err) {
      if (err is FirebaseFunctionsException && err.code == 'unauthenticated') {
        throw StateError('Verification expired. Verify your identity again to delete your account.');
      }
      rethrow;
    } finally {
      _deletingUid = null;
      if (state.value.signedInUid == uid) {
        state.value = state.value.copyWith(busy: false);
      }
    }
  }

  Future<PlayPurchaseVerificationResult> verifyPlayPurchase({
    required String productId,
    required String purchaseToken,
    String? orderId,
    bool silent = false,
  }) async {
    final override = debugVerifyPlayPurchaseOverride;
    if (override != null) {
      return override(
        productId: productId,
        purchaseToken: purchaseToken,
        orderId: orderId,
      );
    }

    if (!isBackendSupported) {
      throw StateError('Firebase backend is unavailable in this runtime.');
    }
    final current = state.value;
    if (!current.isSignedIn) {
      throw StateError('Sign in to verify Google Play purchases.');
    }

    final generation = _sessionGeneration;
    if (!silent) {
      state.value = state.value.copyWith(busy: true, clearError: true);
    }
    try {
      final response = await _functions
          .httpsCallable('verifyPlayPurchase')
          .call<Map<String, dynamic>>(<String, dynamic>{
            'productId': productId,
            'purchaseToken': purchaseToken,
            if (orderId != null && orderId.isNotEmpty) 'orderId': orderId,
          });
      final data = response.data;
      if (_sessionGeneration != generation || state.value.signedInUid != current.signedInUid) {
        throw StateError('Account changed during purchase verification.');
      }
      final balanceAfter = (data['balanceAfter'] as num?)?.toInt();
      if (balanceAfter != null) {
        _applyOptimisticCoinBalance(balanceAfter, deltaSpent: 0);
      }
      _purchasesDirty = true;
      _transactionsDirty = true;
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        await _fetchUserProfileDoc(currentUser).catchError((Object _) {});
      }
      return PlayPurchaseVerificationResult(
        purchaseId: (data['purchaseId'] as String?) ?? '',
        productId: (data['productId'] as String?) ?? productId,
        granted: data['granted'] == true,
        alreadyGranted: data['alreadyGranted'] == true,
        restored: data['restored'] == true,
        balanceAfter: balanceAfter,
        status: data['status'] as String?,
      );
    } catch (err) {
      if (!silent && _sessionGeneration == generation) {
        state.value = state.value.copyWith(lastError: friendlyErrorMessage(err));
      }
      rethrow;
    } finally {
      if (!silent && _sessionGeneration == generation) {
        state.value = state.value.copyWith(busy: false);
      }
    }
  }

  /// Returns true when a [GoogleSignInExceptionCode.canceled] exception appears
  /// to reflect a genuine user dismissal rather than a Play Services/OAuth error
  /// surfaced as cancellation.
  @visibleForTesting
  static bool isUserCanceledGoogleSignIn(GoogleSignInException error) {
    if (error.code != GoogleSignInExceptionCode.canceled) return false;
    final desc = error.description?.trim().toLowerCase() ?? '';
    if (desc.isEmpty) return true;
    const errorIndicators = <String>[
      'developer',
      '28444',
      'config',
      'verified',
      'credential',
      'network',
      'play services',
      'apiexception',
      'permission',
      'disabled',
      'internal error',
      'client',
      'reauth',
    ];
    for (final indicator in errorIndicators) {
      if (desc.contains(indicator)) return false;
    }
    return desc.contains('cancel');
  }

  static String friendlyErrorMessage(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'invalid-email':
          return 'Please enter a valid email address.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Incorrect email or password.';
        case 'email-already-in-use':
          return 'An account already exists with that email address.';
        case 'weak-password':
          return 'Password must be at least 6 characters.';
        case 'too-many-requests':
          return 'Too many attempts. Please try again in a moment.';
        case 'network-request-failed':
          return 'Network error. Please check your internet connection.';
        case 'operation-not-allowed':
          return 'Google sign-in is not enabled on Firebase right now.';
        case 'account-exists-with-different-credential':
          return 'An account already exists with this email using another sign-in method. Sign in with Email & Password instead.';
        case 'user-disabled':
          return 'This account has been disabled.';
        case 'user-mismatch':
          return 'Choose the Google account linked to this GameNest profile.';
        case 'requires-recent-login':
          return 'Please verify your identity again.';
      }
      final msg = error.message?.trim() ?? '';
      return msg.isNotEmpty ? msg : 'Authentication failed (${error.code}).';
    }
    if (error is FirebaseFunctionsException) {
      final msg = error.message?.trim() ?? '';
      return msg.isNotEmpty ? msg : 'Server request failed (${error.code}).';
    }
    if (error is GoogleSignInException) {
      final desc = error.description?.trim() ?? '';
      if (desc.toLowerCase().contains('account reauth failed')) {
        return 'Google couldn’t verify this account. Open your Google account in Android Settings and sign in again if prompted, then retry here.';
      }
      switch (error.code) {
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          final suffix = desc.isNotEmpty ? ' ($desc)' : '';
          return 'Google Sign-In is unavailable for this build configuration$suffix. Please update Google Play Services or use Email & Password.';
        case GoogleSignInExceptionCode.uiUnavailable:
          return 'Google Sign-In prompt could not open right now. Please try again.';
        case GoogleSignInExceptionCode.interrupted:
          return 'Google Sign-In was interrupted. Please try again.';
        case GoogleSignInExceptionCode.unknownError:
          if (desc.toLowerCase().contains('no credential')) {
            return 'No Google account could be used on this device. Check that a Google account is signed in in Settings and Google Play Services is updated, or use Email & Password.';
          }
          return desc.isNotEmpty
              ? desc
              : 'Google sign-in failed. Please try again or use Email & Password.';
        case GoogleSignInExceptionCode.canceled:
        case GoogleSignInExceptionCode.userMismatch:
          return desc.isNotEmpty
              ? desc
              : 'Google sign-in failed (${error.code.name}).';
      }
    }
    final fallback = error.toString().replaceFirst('Bad state: ', '').trim();
    return fallback.isNotEmpty
        ? fallback
        : 'Something went wrong. Please try again.';
  }

  @visibleForTesting
  void setStateForTest(AccountSnapshot snapshot) {
    if (state.value.signedInUid != snapshot.signedInUid && state.value.deletionPending) {
      _stopDeletionChecks();
      _sessionGeneration++;
    }
    state.value = snapshot;
    _syncAdsAndExpiryTimer();
  }

  @visibleForTesting
  Future<void> restoreDeletionCheckForTest() async {
    _storage = await SharedPreferences.getInstance();
    _restoreDeletionCheck(state.value.signedInUid!);
  }

  @visibleForTesting
  void resetForTest() {
    _storage = null;
    _detachUserSession();
    debugSignInWithEmailOverride = null;
    debugSignUpWithEmailOverride = null;
    debugSendPasswordResetOverride = null;
    debugSignInWithGoogleOverride = null;
    debugSignOutOverride = null;
    debugRefreshAccountOverride = null;
    debugSpendCoinsOverride = null;
    debugDebitTransport = null;
    debugRequestDeletionOverride = null;
    debugDeletionReauthOverride = null;
    debugDeletionReloadOverride = null;
    debugVerifyPlayPurchaseOverride = null;
    _deletingUid = null;
    _provisioningFuture = null;
    debugLoadPurchasesOverride = null;
    debugLoadTransactionsOverride = null;
    _resetHistoryPaginationState();
    state.value = const AccountSnapshot();
    AdService.instance.syncPassEntitlement(
      pass: AdFreePassState.empty,
      policy: PassPolicy.allowAll,
    );
  }
}

