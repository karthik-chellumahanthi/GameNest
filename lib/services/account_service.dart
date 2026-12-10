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

enum CoinSpendStatus {
  success,
  notSignedIn,
  offline,
  pendingDeletion,
  insufficientBalance,
  error,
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
    this.backendAvailable = false,
    this.signedInUid,
    this.authEmail,
    this.authDisplayName,
    this.profile,
    this.passPolicy = PassPolicy.allowAll,
    this.effectivePass = AdFreePassState.empty,
    this.purchases = const <PurchaseRecord>[],
    this.transactions = const <CoinTransactionRecord>[],
    this.lastError,
  });

  final bool initialized;
  final bool busy;
  final bool backendAvailable;
  final String? signedInUid;
  final String? authEmail;
  final String? authDisplayName;
  final UserAccountProfile? profile;
  final PassPolicy passPolicy;
  final AdFreePassState effectivePass;
  final List<PurchaseRecord> purchases;
  final List<CoinTransactionRecord> transactions;
  final String? lastError;

  bool get isSignedIn => signedInUid != null;
  bool get isPendingDeletion => profile?.deletion.isPending ?? false;
  String get accountCode => profile?.accountCode ?? '';
  String? get email => profile?.email ?? authEmail;
  String? get displayName => profile?.displayName ?? authDisplayName;
  int get coinBalance => profile?.coinBalance ?? 0;

  AccountSnapshot copyWith({
    bool? initialized,
    bool? busy,
    bool? backendAvailable,
    String? signedInUid,
    bool clearSignedInUid = false,
    String? authEmail,
    bool clearAuthEmail = false,
    String? authDisplayName,
    bool clearAuthDisplayName = false,
    UserAccountProfile? profile,
    bool clearProfile = false,
    PassPolicy? passPolicy,
    AdFreePassState? effectivePass,
    List<PurchaseRecord>? purchases,
    List<CoinTransactionRecord>? transactions,
    String? lastError,
    bool clearError = false,
  }) {
    return AccountSnapshot(
      initialized: initialized ?? this.initialized,
      busy: busy ?? this.busy,
      backendAvailable: backendAvailable ?? this.backendAvailable,
      signedInUid:
          clearSignedInUid ? null : (signedInUid ?? this.signedInUid),
      authEmail: clearAuthEmail ? null : (authEmail ?? this.authEmail),
      authDisplayName: clearAuthDisplayName
          ? null
          : (authDisplayName ?? this.authDisplayName),
      profile: clearProfile ? null : (profile ?? this.profile),
      passPolicy: passPolicy ?? this.passPolicy,
      effectivePass: effectivePass ?? this.effectivePass,
      purchases: purchases ?? this.purchases,
      transactions: transactions ?? this.transactions,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Manages Firebase Authentication, Firestore profile & history streams,
/// offline Ad-Free Pass caching, online-only coin operations, and the 48-hour
/// account deletion + recovery lifecycle.
class AccountService {
  AccountService._();

  static final AccountService instance = AccountService._();

  static const String _functionsRegion = 'asia-south1';
  static const String _appVersion = '1.0.0+1';
  static const String _passCacheKey = 'gamenest_pass_cache_v1';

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
  Future<bool> Function({
    required int amount,
    required String gameId,
    required String reason,
  })? debugCreditGameplayCoinsOverride;

  @visibleForTesting
  Future<AccountDeletionState> Function()? debugRequestDeletionOverride;

  @visibleForTesting
  Future<void> Function()? debugRecoverAccountOverride;

  Future<void>? _initFuture;
  Future<void>? _googleInitFuture;
  bool _googleInitialized = false;
  bool _provisioningInFlight = false;
  Timer? _expiryTimer;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _policySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _purchasesSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _txSub;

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
    final currentUser = auth.currentUser;
    if (currentUser != null) {
      await _loadOfflinePassCache(currentUser.uid);
      _attachUserSession(currentUser, ensureServer: false);
      unawaited(_ensureServerAccountIfOnline());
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
          clearSignedInUid: true,
          clearAuthEmail: true,
          clearAuthDisplayName: true,
          clearProfile: true,
          effectivePass: AdFreePassState.empty,
          purchases: const <PurchaseRecord>[],
          transactions: const <CoinTransactionRecord>[],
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
    _cancelFirestoreListeners();
    state.value = state.value.copyWith(
      backendAvailable: true,
      signedInUid: user.uid,
      authEmail: user.email,
      authDisplayName: user.displayName,
      clearError: true,
    );

    final firestore = FirebaseFirestore.instance;

    _policySub = firestore.doc('appConfig/passPolicy').snapshots().listen(
      (snap) {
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
        if (!snap.exists || snap.data() == null) {
          if (ensureServer || !_provisioningInFlight) {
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
        state.value = state.value.copyWith(
          lastError: friendlyErrorMessage(err),
        );
      },
    );

    _purchasesSub = firestore
        .collection('users')
        .doc(user.uid)
        .collection('purchases')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .listen(
      (snap) {
        final list = snap.docs
            .map((doc) => PurchaseRecord.fromMap(doc.data(), doc.id))
            .toList(growable: false);
        state.value = state.value.copyWith(purchases: list);
      },
      onError: (_) {},
    );

    _txSub = firestore
        .collection('users')
        .doc(user.uid)
        .collection('coinTransactions')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .listen(
      (snap) {
        final list = snap.docs
            .map((doc) => CoinTransactionRecord.fromMap(doc.data(), doc.id))
            .toList(growable: false);
        state.value = state.value.copyWith(transactions: list);
      },
      onError: (_) {},
    );
  }

  void _detachUserSession() {
    _cancelFirestoreListeners();
    _expiryTimer?.cancel();
    _expiryTimer = null;
  }

  void _cancelFirestoreListeners() {
    unawaited(_userSub?.cancel());
    unawaited(_policySub?.cancel());
    unawaited(_purchasesSub?.cancel());
    unawaited(_txSub?.cancel());
    _userSub = null;
    _policySub = null;
    _purchasesSub = null;
    _txSub = null;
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

    final expiresAt = current.effectivePass.expiresAt;
    if (current.effectivePass.isActive && expiresAt != null) {
      final remaining = expiresAt.difference(DateTime.now());
      if (remaining > Duration.zero && remaining <= const Duration(days: 7)) {
        _expiryTimer = Timer(
          remaining + const Duration(seconds: 1),
          () {
            AdService.instance.syncPassEntitlement(
              pass: state.value.effectivePass,
              policy: state.value.passPolicy,
            );
          },
        );
      }
    }
  }

  Future<void> _loadOfflinePassCache(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_passCacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      if (decoded['uid'] != uid) return;

      final passMap = decoded['pass'];
      final policyMap = decoded['policy'];
      final pass = passMap is Map<String, dynamic>
          ? AdFreePassState.fromMap(passMap)
          : AdFreePassState.empty;
      final policy = policyMap is Map<String, dynamic>
          ? PassPolicy.fromMap(policyMap)
          : PassPolicy.allowAll;

      state.value = state.value.copyWith(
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
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode({
        'uid': uid,
        'pass': current.effectivePass.toJson(),
        'policy': current.passPolicy.toJson(),
      });
      await prefs.setString(_passCacheKey, payload);
    } catch (_) {}
  }

  Future<void> _clearOfflinePassCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_passCacheKey);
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
    if (!await ConnectivityHelper.hasInternet()) return;
    await _ensureServerAccount();
  }

  Future<void> _ensureServerAccount() async {
    if (!isBackendSupported || _provisioningInFlight) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _provisioningInFlight = true;
    try {
      await _functions
          .httpsCallable('ensureUserAccount')
          .call<Map<String, dynamic>>(<String, dynamic>{
            'appVersion': _appVersion,
          })
          .timeout(const Duration(seconds: 15));

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (userDoc.exists && userDoc.data() != null) {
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
    } finally {
      _provisioningInFlight = false;
    }
  }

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
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      if (cred.user != null) {
        _attachUserSession(cred.user!, ensureServer: true);
        await _ensureServerAccount();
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
      final current = FirebaseAuth.instance.currentUser ?? cred.user;
      if (current != null) {
        _attachUserSession(current, ensureServer: true);
        await _ensureServerAccount();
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
      final googleUser = await GoogleSignIn.instance.authenticate();
      final idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw StateError('Google sign-in did not return an ID token.');
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final cred = await FirebaseAuth.instance.signInWithCredential(credential);
      if (cred.user != null) {
        _attachUserSession(cred.user!, ensureServer: true);
        await _ensureServerAccount();
      }
      return GoogleSignInOutcome.signedIn;
    } on GoogleSignInException catch (err) {
      if (err.code == GoogleSignInExceptionCode.canceled) {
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

    _detachUserSession();
    await _clearOfflinePassCache();

    if (isBackendSupported) {
      if (_googleInitialized) {
        await GoogleSignIn.instance.signOut().catchError((Object _) {});
      }
      await FirebaseAuth.instance.signOut();
    }

    state.value = state.value.copyWith(
      clearSignedInUid: true,
      clearAuthEmail: true,
      clearAuthDisplayName: true,
      clearProfile: true,
      effectivePass: AdFreePassState.empty,
      purchases: const <PurchaseRecord>[],
      transactions: const <CoinTransactionRecord>[],
      clearError: true,
    );
    _syncAdsAndExpiryTimer();
  }

  Future<void> refreshAccount() async {
    final override = debugRefreshAccountOverride;
    if (override != null) {
      await override();
      return;
    }
    if (!isBackendSupported || !state.value.isSignedIn) return;
    state.value = state.value.copyWith(busy: true, clearError: true);
    try {
      await _ensureServerAccount();
    } catch (err) {
      state.value = state.value.copyWith(lastError: friendlyErrorMessage(err));
      rethrow;
    } finally {
      state.value = state.value.copyWith(busy: false);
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
    if (!current.isSignedIn) {
      return const CoinSpendOutcome(
        status: CoinSpendStatus.notSignedIn,
        message: 'Sign in or create an account to use virtual coins.',
      );
    }
    if (current.isPendingDeletion) {
      return const CoinSpendOutcome(
        status: CoinSpendStatus.pendingDeletion,
        message: 'Recover your account first before spending coins.',
      );
    }
    if (!await ConnectivityHelper.hasInternet()) {
      return const CoinSpendOutcome(
        status: CoinSpendStatus.offline,
        message: 'Connect to the internet to spend coins.',
      );
    }
    if (current.profile != null && current.profile!.coinBalance < amount) {
      return const CoinSpendOutcome(
        status: CoinSpendStatus.insufficientBalance,
        message: 'Not enough coins.',
      );
    }
    if (!isBackendSupported) {
      return const CoinSpendOutcome(
        status: CoinSpendStatus.error,
        message: 'Firebase backend is unavailable.',
      );
    }

    try {
      final requestId =
          'sp_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(99999)}';
      final response = await _functions
          .httpsCallable('spendCoins')
          .call<Map<String, dynamic>>(<String, dynamic>{
            'amount': amount,
            'gameId': gameId,
            'reason': reason,
            'requestId': requestId,
          });
      final balanceAfter = (response.data['balanceAfter'] as num?)?.toInt();
      if (balanceAfter != null) {
        _applyOptimisticCoinBalance(balanceAfter, deltaSpent: amount);
      }
      return CoinSpendOutcome(
        status: CoinSpendStatus.success,
        balanceAfter: balanceAfter,
      );
    } on FirebaseFunctionsException catch (err) {
      if (err.code == 'failed-precondition') {
        final msg = (err.message ?? '').toLowerCase();
        if (msg.contains('deletion')) {
          return CoinSpendOutcome(
            status: CoinSpendStatus.pendingDeletion,
            message: err.message,
          );
        }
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
    }
  }

  Future<bool> creditGameplayCoins({
    required int amount,
    required String gameId,
    required String reason,
  }) async {
    final override = debugCreditGameplayCoinsOverride;
    if (override != null) {
      return override(amount: amount, gameId: gameId, reason: reason);
    }

    final current = state.value;
    if (!isBackendSupported ||
        !current.isSignedIn ||
        current.isPendingDeletion) {
      return false;
    }
    if (!await ConnectivityHelper.hasInternet()) {
      return false;
    }

    try {
      final requestId =
          'cr_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(99999)}';
      final response = await _functions
          .httpsCallable('creditCoins')
          .call<Map<String, dynamic>>(<String, dynamic>{
            'amount': amount,
            'gameId': gameId,
            'reason': reason,
            'requestId': requestId,
          });
      final balanceAfter = (response.data['balanceAfter'] as num?)?.toInt();
      if (balanceAfter != null) {
        _applyOptimisticCoinBalance(balanceAfter, deltaSpent: 0);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  void _applyOptimisticCoinBalance(
    int balanceAfter, {
    required int deltaSpent,
  }) {
    final existing = state.value.profile;
    if (existing == null) return;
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
        deletion: existing.deletion,
      ),
    );
  }

  Future<AccountDeletionState> requestAccountDeletion() async {
    final override = debugRequestDeletionOverride;
    if (override != null) return override();

    if (!isBackendSupported) {
      throw StateError('Firebase backend is unavailable in this runtime.');
    }
    state.value = state.value.copyWith(busy: true, clearError: true);
    try {
      final response = await _functions
          .httpsCallable('requestAccountDeletion')
          .call<Map<String, dynamic>>(<String, dynamic>{
            'confirmationPhrase': 'delete',
            'acknowledgedPermanentLoss': true,
          });

      final requestedMs = (response.data['requestedAtMs'] as num?)?.toInt();
      final scheduledMs =
          (response.data['scheduledPurgeAtMs'] as num?)?.toInt();
      final deletion = AccountDeletionState(
        status: DeletionStatus.pending,
        requestedAt: requestedMs != null
            ? DateTime.fromMillisecondsSinceEpoch(requestedMs)
            : DateTime.now(),
        scheduledPurgeAt: scheduledMs != null
            ? DateTime.fromMillisecondsSinceEpoch(scheduledMs)
            : DateTime.now().add(const Duration(hours: 48)),
      );

      final existing = state.value.profile;
      if (existing != null) {
        state.value = state.value.copyWith(
          profile: UserAccountProfile(
            uid: existing.uid,
            accountCode: existing.accountCode,
            email: existing.email,
            displayName: existing.displayName,
            authProvider: existing.authProvider,
            createdAt: existing.createdAt,
            lastLoginAt: existing.lastLoginAt,
            coinBalance: existing.coinBalance,
            totalCoinsPurchased: existing.totalCoinsPurchased,
            totalCoinsSpent: existing.totalCoinsSpent,
            adFreePass: existing.adFreePass,
            deletion: deletion,
          ),
        );
      }
      return deletion;
    } catch (err) {
      state.value = state.value.copyWith(lastError: friendlyErrorMessage(err));
      rethrow;
    } finally {
      state.value = state.value.copyWith(busy: false);
    }
  }

  Future<void> recoverAccount() async {
    final override = debugRecoverAccountOverride;
    if (override != null) {
      await override();
      return;
    }

    if (!isBackendSupported) {
      throw StateError('Firebase backend is unavailable in this runtime.');
    }
    state.value = state.value.copyWith(busy: true, clearError: true);
    try {
      await _functions.httpsCallable('recoverAccount').call<Map<String, dynamic>>();
      final existing = state.value.profile;
      if (existing != null) {
        state.value = state.value.copyWith(
          profile: UserAccountProfile(
            uid: existing.uid,
            accountCode: existing.accountCode,
            email: existing.email,
            displayName: existing.displayName,
            authProvider: existing.authProvider,
            createdAt: existing.createdAt,
            lastLoginAt: existing.lastLoginAt,
            coinBalance: existing.coinBalance,
            totalCoinsPurchased: existing.totalCoinsPurchased,
            totalCoinsSpent: existing.totalCoinsSpent,
            adFreePass: existing.adFreePass,
            deletion: AccountDeletionState(
              status: DeletionStatus.none,
              recoveredAt: DateTime.now(),
            ),
          ),
        );
      }
    } catch (err) {
      state.value = state.value.copyWith(lastError: friendlyErrorMessage(err));
      rethrow;
    } finally {
      state.value = state.value.copyWith(busy: false);
    }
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
      }
      return error.message ?? 'Authentication failed.';
    }
    if (error is FirebaseFunctionsException) {
      return error.message ?? 'Server request failed (${error.code}).';
    }
    if (error is GoogleSignInException) {
      return error.description ?? 'Google sign-in failed.';
    }
    return error.toString().replaceFirst('Bad state: ', '');
  }

  @visibleForTesting
  void setStateForTest(AccountSnapshot snapshot) {
    state.value = snapshot;
    _syncAdsAndExpiryTimer();
  }

  @visibleForTesting
  void resetForTest() {
    _detachUserSession();
    debugSignInWithEmailOverride = null;
    debugSignUpWithEmailOverride = null;
    debugSendPasswordResetOverride = null;
    debugSignInWithGoogleOverride = null;
    debugSignOutOverride = null;
    debugRefreshAccountOverride = null;
    debugSpendCoinsOverride = null;
    debugCreditGameplayCoinsOverride = null;
    debugRequestDeletionOverride = null;
    debugRecoverAccountOverride = null;
    state.value = const AccountSnapshot();
    AdService.instance.syncPassEntitlement(
      pass: AdFreePassState.empty,
      policy: PassPolicy.allowAll,
    );
  }
}

