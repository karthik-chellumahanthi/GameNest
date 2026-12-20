import 'dart:async';
import 'remote_config_service.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'account_service.dart';

enum BillingOfferKind { subscription, lifetimePass, coinPack }

class StoreOffer {
  const StoreOffer({
    required this.productId,
    required this.title,
    required this.fallbackPrice,
    required this.kind,
    this.subtitle,
  });

  final String productId;
  final String title;
  final String fallbackPrice;
  final BillingOfferKind kind;
  final String? subtitle;

  bool get isCoin => kind == BillingOfferKind.coinPack;
  bool get isSubscription => kind == BillingOfferKind.subscription;
}

class StoreOfferCatalog {
  StoreOfferCatalog._();

  static const monthlyPass = StoreOffer(
    productId: 'ad_free_monthly',
    title: 'Monthly Pass',
    subtitle: 'Renews monthly unless canceled',
    fallbackPrice: '₹15 / month',
    kind: BillingOfferKind.subscription,
  );

  static const yearlyPass = StoreOffer(
    productId: 'ad_free_yearly',
    title: 'Yearly Pass',
    subtitle: 'Renews yearly unless canceled',
    fallbackPrice: '₹120 / year',
    kind: BillingOfferKind.subscription,
  );

  static const lifetimePass = StoreOffer(
    productId: 'ad_free_lifetime',
    title: 'Lifetime Pass',
    subtitle: 'One payment for the life of GameNest',
    fallbackPrice: '₹230',
    kind: BillingOfferKind.lifetimePass,
  );

  static const coins100 = StoreOffer(
    productId: 'coins_100',
    title: '100 coins',
    fallbackPrice: '₹12',
    kind: BillingOfferKind.coinPack,
  );

  static const coins230 = StoreOffer(
    productId: 'coins_230',
    title: '230 coins',
    fallbackPrice: '₹25',
    kind: BillingOfferKind.coinPack,
  );

  static const coins450 = StoreOffer(
    productId: 'coins_450',
    title: '450 coins',
    fallbackPrice: '₹40',
    kind: BillingOfferKind.coinPack,
  );

  static const List<StoreOffer> passes = [
    monthlyPass,
    yearlyPass,
    lifetimePass,
  ];

  static const List<StoreOffer> coins = [coins100, coins230, coins450];

  static const List<StoreOffer> all = [...passes, ...coins];

  static final Set<String> allIds = {for (final offer in all) offer.productId};

  static StoreOffer? byId(String productId) {
    for (final offer in all) {
      if (offer.productId == productId) return offer;
    }
    return null;
  }
}

enum BillingLaunchResult {
  launched,
  requiresAccount,
  storeUnavailable,
  productUnavailable,
  passAlreadyOwned,
  failed,
}

class BillingState {
  const BillingState({
    this.initialized = false,
    this.storeAvailable = false,
    this.loadingCatalog = false,
    this.purchasePending = false,
    this.restoring = false,
    this.activeProductId,
    this.pendingProductIds = const <String>{},
    this.products = const <String, ProductDetails>{},
    this.errorMessage,
    this.noticeMessage,
  });

  final bool initialized;
  final bool storeAvailable;
  final bool loadingCatalog;
  final bool purchasePending;
  final bool restoring;
  final String? activeProductId;
  final Set<String> pendingProductIds;
  final Map<String, ProductDetails> products;
  final String? errorMessage;
  final String? noticeMessage;

  bool get hasAnyLiveProduct => storeAvailable && products.isNotEmpty;
  bool get isBusy => loadingCatalog || purchasePending || restoring;

  bool hasProduct(String productId) => products.containsKey(productId);

  bool get hasPendingPass => pendingProductIds.any(
    (id) => StoreOfferCatalog.byId(id)?.isCoin == false,
  );

  bool blocksOffer(StoreOffer offer, AccountSnapshot account) {
    if (purchasePending ||
        restoring ||
        pendingProductIds.contains(offer.productId)) {
      return true;
    }
    return !offer.isCoin &&
        (hasPendingPass || account.effectivePass.isActiveNow());
  }

  String priceForOffer(StoreOffer offer) =>
      products[offer.productId]?.price ?? offer.fallbackPrice;

  BillingState copyWith({
    bool? initialized,
    bool? storeAvailable,
    bool? loadingCatalog,
    bool? purchasePending,
    bool? restoring,
    String? activeProductId,
    Set<String>? pendingProductIds,
    bool clearActiveProduct = false,
    Map<String, ProductDetails>? products,
    String? errorMessage,
    bool clearError = false,
    String? noticeMessage,
    bool clearNotice = false,
  }) {
    return BillingState(
      initialized: initialized ?? this.initialized,
      storeAvailable: storeAvailable ?? this.storeAvailable,
      loadingCatalog: loadingCatalog ?? this.loadingCatalog,
      purchasePending: purchasePending ?? this.purchasePending,
      restoring: restoring ?? this.restoring,
      pendingProductIds: pendingProductIds ?? this.pendingProductIds,
      activeProductId: clearActiveProduct
          ? null
          : (activeProductId ?? this.activeProductId),
      products: products ?? this.products,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      noticeMessage: clearNotice ? null : (noticeMessage ?? this.noticeMessage),
    );
  }
}

/// Manages Google Play Billing product queries, checkout launch, stream
/// listening, server-side verification, acknowledgment/consumption, and restores.
class BillingService with WidgetsBindingObserver {
  BillingService._();

  static final BillingService instance = BillingService._();

  final ValueNotifier<BillingState> state = ValueNotifier<BillingState>(
    const BillingState(),
  );

  @visibleForTesting
  Future<bool> Function()? debugIsAvailableOverride;

  @visibleForTesting
  Future<List<ProductDetails>> Function(Set<String> productIds)?
  debugQueryProductsOverride;

  @visibleForTesting
  Future<bool> Function(StoreOffer offer)? debugLaunchPurchaseOverride;

  @visibleForTesting
  Future<void> Function()? debugRestoreOverride;

  @visibleForTesting
  Future<List<PurchaseDetails>> Function()? debugQueryPurchasesOverride;

  Future<void>? _initFuture;
  Future<void>? _catalogFuture;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  VoidCallback? _accountListener;
  final Set<String> _inFlightTokens = <String>{};
  final Map<String, PurchaseDetails> _deferredPurchases = {};
  final Map<String, DateTime> _verifiedAt = {};
  String? _accountUid;
  DateTime? _nextExpiry;
  int _paymentRevision = 0;

  bool get _isWidgetTest => WidgetsBinding.instance.runtimeType
      .toString()
      .endsWith('TestWidgetsFlutterBinding');

  bool get isSupportedPlatform =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !_isWidgetTest;

  bool get canQueryProducts =>
      isSupportedPlatform || debugQueryProductsOverride != null;

  InAppPurchase get _iap => InAppPurchase.instance;

  /// Starts the global Google Play [purchaseStream] listener and queries
  /// Play Store pricing on Android. Safe no-op in widget tests without overrides.
  Future<void> initialize() {
    return _initFuture ??= _initializeInternal();
  }

  Future<void> _initializeInternal() async {
    final account = AccountService.instance.state.value;
    _accountUid = account.signedInUid;
    _nextExpiry = account.effectivePass.nextExpiry();
    _accountListener ??= _onAccountChanged;
    AccountService.instance.state.addListener(_accountListener!);

    if (!isSupportedPlatform && debugQueryProductsOverride == null) {
      state.value = state.value.copyWith(initialized: true);
      return;
    }

    if (isSupportedPlatform) {
      WidgetsBinding.instance.addObserver(this);
      await _purchaseSub?.cancel();
      _purchaseSub = _iap.purchaseStream.listen(
        _onPurchaseUpdates,
        onError: (Object err) {
          state.value = state.value.copyWith(
            purchasePending: false,
            clearActiveProduct: true,
            errorMessage: AccountService.friendlyErrorMessage(err),
          );
        },
      );
      unawaited(_recoverPendingPayments());
    }

    state.value = state.value.copyWith(initialized: true);
    await loadProducts();
  }

  void _onAccountChanged() {
    final account = AccountService.instance.state.value;
    final expired =
        _nextExpiry != null && !_nextExpiry!.isAfter(DateTime.now());
    _nextExpiry = account.effectivePass.nextExpiry();
    if (_accountUid == account.signedInUid) {
      if (expired) unawaited(_recoverPendingPayments());
      return;
    }
    _accountUid = account.signedInUid;
    _paymentRevision++;
    _verifiedAt.clear();
    state.value = state.value.copyWith(
      purchasePending: false,
      clearActiveProduct: true,
      pendingProductIds: const {},
      restoring: false,
      clearNotice: true,
      clearError: true,
    );
    if (!account.isSignedIn) return;
    final pending = _deferredPurchases.values.where(_belongsToAccount).toList();
    for (final purchase in pending) {
      _deferredPurchases.remove(
        purchase.verificationData.serverVerificationData,
      );
    }
    if (pending.isNotEmpty) unawaited(_onPurchaseUpdates(pending));
    unawaited(_recoverPendingPayments());
  }

  bool _belongsToAccount(PurchaseDetails purchase) {
    if (purchase is! GooglePlayPurchaseDetails) return true;
    final owner = purchase.billingClientPurchase.obfuscatedAccountId;
    return owner == null ||
        owner.isEmpty ||
        owner == AccountService.instance.state.value.signedInUid;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && isSupportedPlatform) {
      unawaited(_recoverPendingPayments());
    }
  }

  Future<List<PurchaseDetails>> _queryOwned(String uid) async {
    final override = debugQueryPurchasesOverride;
    if (override != null) return override();
    final android = _iap
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final response = await android.queryPastPurchases(applicationUserName: uid);
    if (response.error != null) {
      throw StateError(
        'Could not check Google Play purchases. Please try again.',
      );
    }
    return response.pastPurchases;
  }

  @visibleForTesting
  Future<void> recoverPaymentsForTest() => _recoverPendingPayments();

  Future<void> _recoverPendingPayments() async {
    if (!isSupportedPlatform && debugQueryPurchasesOverride == null) return;
    try {
      await _reconcilePurchases();
    } catch (_) {
      // The stream stays subscribed; the next resume retries the Play query.
    }
  }

  /// A successful inventory replaces the delayed-order list. A failed query
  /// must not erase pending payments or authorize a second subscription.
  Future<bool> _reconcilePurchases({bool restore = false}) async {
    final uid = AccountService.instance.state.value.signedInUid;
    if (uid == null) return false;
    final revision = ++_paymentRevision;
    final inventory = await _queryOwned(
      uid,
    ).timeout(const Duration(seconds: 15));
    if (AccountService.instance.state.value.signedInUid != uid ||
        revision != _paymentRevision) {
      throw StateError('Your purchases changed. Please check again.');
    }
    final owned = inventory
        .where(_belongsToAccount)
        .where((p) => StoreOfferCatalog.byId(p.productID) != null)
        .toList();
    final pending = {
      for (final p in owned)
        if (p.status == PurchaseStatus.pending) p.productID,
    };
    final previous = state.value;
    final activeId = previous.activeProductId;
    final released =
        activeId != null &&
        (pending.contains(activeId) ||
            (!owned.any((p) => p.productID == activeId) &&
                !_inFlightTokens.any((key) => key.startsWith('$activeId:'))));
    state.value = previous.copyWith(
      pendingProductIds: pending,
      purchasePending: released ? false : null,
      clearActiveProduct: released,
      clearNotice: pending.isEmpty && previous.pendingProductIds.isNotEmpty,
    );
    var ownsPass = false;
    for (final p in owned) {
      if (AccountService.instance.state.value.signedInUid != uid) break;
      final offer = StoreOfferCatalog.byId(p.productID)!;
      if (!offer.isCoin) ownsPass = true;
      if (p.status == PurchaseStatus.pending) continue;
      final last = _verifiedAt[p.verificationData.serverVerificationData];
      final covered = AccountService.instance.state.value.effectivePass
          .currentGrants()
          .any((grant) => grant.productId == p.productID);
      final fresh =
          last != null &&
          DateTime.now().difference(last) < const Duration(hours: 6);
      final background =
          !restore &&
          !offer.isCoin &&
          !p.pendingCompletePurchase &&
          activeId != p.productID;
      if (background && covered && fresh) continue;
      await _processSinglePurchase(p, silent: background);
    }
    return ownsPass;
  }

  /// Fetches live Google Play Store product details and localized pricing.
  Future<void> loadProducts({bool force = false}) {
    if (!force && _catalogFuture != null) {
      return _catalogFuture!;
    }
    final load = _loadProductsInternal().whenComplete(() {
      _catalogFuture = null;
    });
    _catalogFuture = load;
    return load;
  }

  Future<void> _loadProductsInternal() async {
    if (!isSupportedPlatform &&
        debugIsAvailableOverride == null &&
        debugQueryProductsOverride == null) {
      return;
    }

    state.value = state.value.copyWith(loadingCatalog: true, clearError: true);
    try {
      final available = debugIsAvailableOverride != null
          ? await debugIsAvailableOverride!()
          : await _iap.isAvailable();

      if (!available) {
        state.value = state.value.copyWith(
          storeAvailable: false,
          products: const <String, ProductDetails>{},
        );
        return;
      }

      if (debugQueryProductsOverride != null) {
        final mocked = await debugQueryProductsOverride!(
          StoreOfferCatalog.allIds,
        );
        state.value = state.value.copyWith(
          storeAvailable: true,
          products: {for (final item in mocked) item.id: item},
        );
        return;
      }

      final response = await _iap.queryProductDetails(StoreOfferCatalog.allIds);
      final map = <String, ProductDetails>{};
      for (final details in response.productDetails) {
        map.putIfAbsent(details.id, () => details);
      }

      state.value = state.value.copyWith(
        storeAvailable: true,
        products: map,
        errorMessage: response.error?.message,
      );
    } catch (err) {
      state.value = state.value.copyWith(
        storeAvailable: false,
        errorMessage: AccountService.friendlyErrorMessage(err),
      );
    } finally {
      state.value = state.value.copyWith(loadingCatalog: false);
    }
  }

  /// Launches the Google Play Billing flow for [offer] after checking auth and
  /// active catalog availability.
  Future<BillingLaunchResult> purchaseOffer(
    StoreOffer offer, {
    bool Function()? canLaunch,
  }) async {
    if (RemoteConfigService.instance.state.value.blocksAccess ||
        state.value.purchasePending ||
        state.value.restoring) {
      return BillingLaunchResult.failed;
    }
    final account = AccountService.instance.state.value;
    if (!account.isSignedIn) {
      return BillingLaunchResult.requiresAccount;
    }

    if (state.value.blocksOffer(offer, account)) {
      return offer.isCoin
          ? BillingLaunchResult.failed
          : BillingLaunchResult.passAlreadyOwned;
    }
    state.value = state.value.copyWith(clearError: true, clearNotice: true);
    final launchOverride = debugLaunchPurchaseOverride;
    if (!isSupportedPlatform && launchOverride == null) {
      return BillingLaunchResult.storeUnavailable;
    }

    var current = state.value;
    if (launchOverride == null &&
        (!current.storeAvailable || !current.hasProduct(offer.productId))) {
      await loadProducts(force: true);
      current = state.value;
    }

    if (launchOverride == null && !current.storeAvailable) {
      return BillingLaunchResult.storeUnavailable;
    }

    if (AccountService.instance.state.value.signedInUid !=
        account.signedInUid) {
      return BillingLaunchResult.requiresAccount;
    }
    final details = current.products[offer.productId];
    if (RemoteConfigService.instance.state.value.blocksAccess ||
        state.value.blocksOffer(offer, AccountService.instance.state.value)) {
      return BillingLaunchResult.failed;
    }
    if (launchOverride == null && details == null) {
      return BillingLaunchResult.productUnavailable;
    }

    if (!offer.isCoin &&
        (isSupportedPlatform || debugQueryPurchasesOverride != null)) {
      state.value = state.value.copyWith(restoring: true);
      try {
        final ownsPass = await _reconcilePurchases();
        await AccountService.instance.refreshPassBeforeCheckout(
          account.signedInUid!,
        );
        if (ownsPass ||
            AccountService.instance.state.value.effectivePass.isActiveNow()) {
          return BillingLaunchResult.passAlreadyOwned;
        }
      } catch (_) {
        if (AccountService.instance.state.value.signedInUid ==
            account.signedInUid) {
          state.value = state.value.copyWith(
            errorMessage:
                'Could not check existing passes. Please refresh and try again.',
          );
        }
        return BillingLaunchResult.failed;
      } finally {
        if (AccountService.instance.state.value.signedInUid ==
            account.signedInUid) {
          state.value = state.value.copyWith(restoring: false);
        }
      }
    }
    final latest = AccountService.instance.state.value;
    if (latest.signedInUid != account.signedInUid) {
      return BillingLaunchResult.requiresAccount;
    }
    if (RemoteConfigService.instance.state.value.blocksAccess ||
        state.value.blocksOffer(offer, latest) ||
        canLaunch?.call() == false) {
      return BillingLaunchResult.failed;
    }
    _paymentRevision++;
    state.value = state.value.copyWith(
      purchasePending: true,
      activeProductId: offer.productId,
      clearError: true,
      clearNotice: true,
    );

    try {
      final bool started;
      if (launchOverride != null) {
        started = await launchOverride(offer);
      } else {
        final PurchaseParam param = details is GooglePlayProductDetails
            ? GooglePlayPurchaseParam(
                productDetails: details,
                applicationUserName: account.signedInUid,
                offerToken: details.offerToken,
              )
            : PurchaseParam(
                productDetails: details!,
                applicationUserName: account.signedInUid,
              );

        if (offer.isCoin) {
          // Consumables are verified and consumed only after server credit succeeds.
          started = await _iap.buyConsumable(
            purchaseParam: param,
            autoConsume: false,
          );
        } else {
          started = await _iap.buyNonConsumable(purchaseParam: param);
        }
      }

      if (AccountService.instance.state.value.signedInUid !=
          account.signedInUid) {
        return BillingLaunchResult.requiresAccount;
      }
      if (!started) {
        state.value = state.value.copyWith(
          purchasePending: false,
          clearActiveProduct: true,
        );
        return BillingLaunchResult.failed;
      }
      return BillingLaunchResult.launched;
    } catch (err) {
      if (AccountService.instance.state.value.signedInUid !=
          account.signedInUid) {
        return BillingLaunchResult.requiresAccount;
      }
      state.value = state.value.copyWith(
        purchasePending: false,
        clearActiveProduct: true,
        errorMessage: AccountService.friendlyErrorMessage(err),
      );
      return BillingLaunchResult.failed;
    }
  }

  /// Queries Google Play for unconsumed / active subscriptions & Lifetime Pass
  /// and verifies them through Firebase Functions for the signed-in account.
  Future<void> restorePurchases() async {
    if (state.value.purchasePending || state.value.restoring) return;
    final account = AccountService.instance.state.value;
    if (!account.isSignedIn) {
      state.value = state.value.copyWith(
        errorMessage: 'Sign in first to restore Google Play purchases.',
      );
      return;
    }

    state.value = state.value.copyWith(
      restoring: true,
      clearError: true,
      clearNotice: true,
    );
    try {
      if (debugRestoreOverride != null) {
        await debugRestoreOverride!();
      } else if (isSupportedPlatform || debugQueryPurchasesOverride != null) {
        await _reconcilePurchases(restore: true);
      }
      if (AccountService.instance.state.value.signedInUid !=
          account.signedInUid) {
        return;
      }
      await AccountService.instance.refreshAccount().catchError((Object _) {});
      if (AccountService.instance.state.value.signedInUid !=
          account.signedInUid) {
        return;
      }
      if (state.value.noticeMessage == null &&
          state.value.errorMessage == null) {
        state.value = state.value.copyWith(
          noticeMessage: 'Synced purchases with Google Play and your account.',
        );
      }
    } catch (err) {
      if (AccountService.instance.state.value.signedInUid !=
          account.signedInUid) {
        return;
      }
      state.value = state.value.copyWith(
        errorMessage: AccountService.friendlyErrorMessage(err),
      );
    } finally {
      if (AccountService.instance.state.value.signedInUid ==
          account.signedInUid) {
        state.value = state.value.copyWith(restoring: false);
      }
    }
  }

  /// Processes incoming purchase updates from Google Play or unit tests.
  Future<void> handlePurchaseUpdatesForTest(List<PurchaseDetails> purchases) =>
      _onPurchaseUpdates(purchases);

  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    _paymentRevision++;
    for (final purchase in purchases) {
      if (AccountService.instance.state.value.isSignedIn) {
        if (!_belongsToAccount(purchase)) continue;
      } else if (purchase.status != PurchaseStatus.purchased &&
          purchase.status != PurchaseStatus.restored) {
        // Don't display an earlier account's pending orders or errors to a
        // guest. Signing in queries Play for that user's current inventory.
        continue;
      }
      await _processSinglePurchase(purchase);
    }
  }

  Future<void> _processSinglePurchase(
    PurchaseDetails purchase, {
    bool silent = false,
  }) async {
    final productId = purchase.productID;
    final otherCheckout =
        state.value.purchasePending &&
        productId.isNotEmpty &&
        state.value.activeProductId != productId;
    if (state.value.pendingProductIds.contains(productId) &&
        purchase.status != PurchaseStatus.pending) {
      state.value = state.value.copyWith(
        pendingProductIds: {...state.value.pendingProductIds}
          ..remove(productId),
      );
    }
    switch (purchase.status) {
      case PurchaseStatus.pending:
        state.value = state.value.copyWith(
          purchasePending: otherCheckout,
          clearActiveProduct: !otherCheckout,
          pendingProductIds: {...state.value.pendingProductIds, productId},
          clearError: true,
        );
        return;

      case PurchaseStatus.canceled:
        if (otherCheckout) return;
        state.value = state.value.copyWith(
          purchasePending: false,
          clearActiveProduct: true,
          noticeMessage: 'Purchase canceled.',
          clearError: true,
        );
        return;

      case PurchaseStatus.error:
        if (otherCheckout) return;
        final message = purchase.error?.message.trim().isNotEmpty == true
            ? purchase.error!.message
            : 'Google Play could not complete the purchase.';
        state.value = state.value.copyWith(
          purchasePending: false,
          clearActiveProduct: true,
          errorMessage: message,
        );
        return;

      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        await _verifyAndFinalizePurchase(
          purchase,
          silent: silent || otherCheckout,
        );
        return;
    }
  }

  Future<void> _verifyAndFinalizePurchase(
    PurchaseDetails purchase, {
    required bool silent,
  }) async {
    final account = AccountService.instance.state.value;
    if (!account.isSignedIn) {
      _deferredPurchases[purchase.verificationData.serverVerificationData] =
          purchase;
      state.value = state.value.copyWith(
        purchasePending: false,
        clearActiveProduct: true,
        noticeMessage:
            'Sign in or create an account to save your Google Play purchase.',
      );
      return;
    }

    final token = purchase.verificationData.serverVerificationData;
    bool canReport() =>
        !silent &&
        AccountService.instance.state.value.signedInUid ==
            account.signedInUid &&
        (!state.value.purchasePending ||
            state.value.activeProductId == purchase.productID);
    if (token.isEmpty) {
      if (!canReport()) return;
      state.value = state.value.copyWith(
        purchasePending: false,
        clearActiveProduct: true,
        errorMessage: 'Missing Google Play purchase token for verification.',
      );
      return;
    }

    final dedupeKey = '${purchase.productID}:${account.signedInUid}:$token';
    if (!_inFlightTokens.add(dedupeKey)) {
      return;
    }

    try {
      final result = await AccountService.instance.verifyPlayPurchase(
        productId: purchase.productID,
        purchaseToken: token,
        orderId: purchase.purchaseID,
        silent: silent,
      );

      final offer = StoreOfferCatalog.byId(purchase.productID);
      if (AccountService.instance.state.value.signedInUid !=
          account.signedInUid) {
        return;
      }
      if (result.granted && offer?.isCoin == false) {
        _verifiedAt[token] = DateTime.now();
      }
      if (isSupportedPlatform && result.granted) {
        if (offer?.isCoin == true) {
          try {
            final androidAddition = _iap
                .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
            await androidAddition.consumePurchase(purchase);
          } catch (_) {
            // Backend verification already consumes via Play Developer API.
          }
        } else if (purchase.pendingCompletePurchase) {
          try {
            await _iap.completePurchase(purchase);
          } catch (_) {}
        }
      }

      if (!canReport()) return;
      final label = offer?.title ?? purchase.productID;
      final notice = !result.granted
          ? '$label status updated (${result.status ?? 'pending'}).'
          : result.restored || purchase.status == PurchaseStatus.restored
          ? '$label restored to your GameNest account.'
          : '$label activated on your GameNest account!';

      state.value = state.value.copyWith(
        purchasePending: false,
        clearActiveProduct: true,
        noticeMessage: notice,
        clearError: true,
      );
    } catch (err) {
      if (!canReport()) return;
      state.value = state.value.copyWith(
        purchasePending: false,
        clearActiveProduct: true,
        errorMessage: AccountService.friendlyErrorMessage(err),
      );
    } finally {
      _inFlightTokens.remove(dedupeKey);
    }
  }

  void clearFeedback() {
    state.value = state.value.copyWith(clearError: true, clearNotice: true);
  }

  @visibleForTesting
  void setStateForTest(BillingState next) {
    state.value = next;
  }

  @visibleForTesting
  void resetForTest() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_purchaseSub?.cancel());
    _purchaseSub = null;
    if (_accountListener != null) {
      AccountService.instance.state.removeListener(_accountListener!);
      _accountListener = null;
    }
    _initFuture = null;
    _catalogFuture = null;
    _inFlightTokens.clear();
    _deferredPurchases.clear();
    _verifiedAt.clear();
    _accountUid = null;
    _nextExpiry = null;
    _paymentRevision++;
    debugQueryPurchasesOverride = null;
    debugIsAvailableOverride = null;
    debugQueryProductsOverride = null;
    debugLaunchPurchaseOverride = null;
    debugRestoreOverride = null;
    state.value = const BillingState();
  }
}
