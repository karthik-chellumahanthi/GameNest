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

  static const List<StoreOffer> coins = [
    coins100,
    coins230,
    coins450,
  ];

  static const List<StoreOffer> all = [
    ...passes,
    ...coins,
  ];

  static final Set<String> allIds = {
    for (final offer in all) offer.productId,
  };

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
  final Map<String, ProductDetails> products;
  final String? errorMessage;
  final String? noticeMessage;

  bool get hasAnyLiveProduct => storeAvailable && products.isNotEmpty;
  bool get isBusy => loadingCatalog || purchasePending || restoring;

  bool hasProduct(String productId) => products.containsKey(productId);

  String priceForOffer(StoreOffer offer) =>
      products[offer.productId]?.price ?? offer.fallbackPrice;

  BillingState copyWith({
    bool? initialized,
    bool? storeAvailable,
    bool? loadingCatalog,
    bool? purchasePending,
    bool? restoring,
    String? activeProductId,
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

  Future<void>? _initFuture;
  Future<void>? _catalogFuture;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  VoidCallback? _accountListener;
  final Set<String> _inFlightTokens = <String>{};
  final List<PurchaseDetails> _deferredPurchases = <PurchaseDetails>[];

  bool get _isWidgetTest => WidgetsBinding.instance.runtimeType
      .toString()
      .endsWith('TestWidgetsFlutterBinding');

  bool get isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android && !_isWidgetTest;

  bool get canQueryProducts =>
      isSupportedPlatform || debugQueryProductsOverride != null;

  InAppPurchase get _iap => InAppPurchase.instance;

  /// Starts the global Google Play [purchaseStream] listener and queries
  /// Play Store pricing on Android. Safe no-op in widget tests without overrides.
  Future<void> initialize() {
    return _initFuture ??= _initializeInternal();
  }

  Future<void> _initializeInternal() async {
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
    if (AccountService.instance.state.value.isSignedIn &&
        _deferredPurchases.isNotEmpty) {
      final pending = List<PurchaseDetails>.from(_deferredPurchases);
      _deferredPurchases.clear();
      unawaited(_onPurchaseUpdates(pending));
    }
  }

  bool _queryingPayments = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && isSupportedPlatform) {
      unawaited(_recoverPendingPayments());
    }
  }

  Future<void> _recoverPendingPayments() async {
    if (_queryingPayments) return;
    _queryingPayments = true;
    try {
      final android = _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
      final response = await android.queryPastPurchases();
      if (response.error != null) return;
      for (final purchase in response.pastPurchases) {
        final owner = purchase.billingClientPurchase.obfuscatedAccountId;
        final uid = AccountService.instance.state.value.signedInUid;
        if (uid != null && owner != null && owner != uid) continue;
        if (StoreOfferCatalog.byId(purchase.productID) == null) continue;
        if (purchase.pendingCompletePurchase || StoreOfferCatalog.byId(purchase.productID)?.isCoin == true) {
          await _processSinglePurchase(purchase);
        }
      }
    } catch (_) {
      // The stream stays subscribed; the next resume retries the Play query.
    } finally {
      _queryingPayments = false;
    }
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

    state.value = state.value.copyWith(
      loadingCatalog: true,
      clearError: true,
    );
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
        final mocked = await debugQueryProductsOverride!(StoreOfferCatalog.allIds);
        state.value = state.value.copyWith(
          storeAvailable: true,
          products: {
            for (final item in mocked) item.id: item,
          },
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
  Future<BillingLaunchResult> purchaseOffer(StoreOffer offer) async {
    if (RemoteConfigService.instance.state.value.blocksAccess || state.value.purchasePending) {
      return BillingLaunchResult.failed;
    }
    final account = AccountService.instance.state.value;
    if (!account.isSignedIn) {
      return BillingLaunchResult.requiresAccount;
    }

    state.value = state.value.copyWith(clearError: true, clearNotice: true);

    if (debugLaunchPurchaseOverride != null) {
      state.value = state.value.copyWith(
        purchasePending: true,
        activeProductId: offer.productId,
      );
      try {
        final ok = await debugLaunchPurchaseOverride!(offer);
        return ok
            ? BillingLaunchResult.launched
            : BillingLaunchResult.failed;
      } catch (err) {
        state.value = state.value.copyWith(
          purchasePending: false,
          clearActiveProduct: true,
          errorMessage: AccountService.friendlyErrorMessage(err),
        );
        return BillingLaunchResult.failed;
      }
    }

    if (!isSupportedPlatform) {
      return BillingLaunchResult.storeUnavailable;
    }

    var current = state.value;
    if (!current.storeAvailable || !current.hasProduct(offer.productId)) {
      await loadProducts(force: true);
      current = state.value;
    }

    if (!current.storeAvailable) {
      return BillingLaunchResult.storeUnavailable;
    }

    if (AccountService.instance.state.value.signedInUid != account.signedInUid) {
      return BillingLaunchResult.requiresAccount;
    }
    final details = current.products[offer.productId];
    if (RemoteConfigService.instance.state.value.blocksAccess || state.value.purchasePending) {
      return BillingLaunchResult.failed;
    }
    if (details == null) {
      return BillingLaunchResult.productUnavailable;
    }

    state.value = state.value.copyWith(
      purchasePending: true,
      activeProductId: offer.productId,
      clearError: true,
      clearNotice: true,
    );

    try {
      final PurchaseParam param = details is GooglePlayProductDetails
          ? GooglePlayPurchaseParam(
              productDetails: details,
              applicationUserName: account.signedInUid,
              offerToken: details.offerToken,
            )
          : PurchaseParam(
              productDetails: details,
              applicationUserName: account.signedInUid,
            );

      final bool started;
      if (offer.isCoin) {
        // Consumables are verified and consumed only after server credit succeeds.
        started = await _iap.buyConsumable(
          purchaseParam: param,
          autoConsume: false,
        );
      } else {
        started = await _iap.buyNonConsumable(purchaseParam: param);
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
      } else if (isSupportedPlatform) {
        await _iap.restorePurchases(applicationUserName: account.signedInUid);
      }
      await AccountService.instance.refreshAccount().catchError((Object _) {});
      if (state.value.noticeMessage == null &&
          state.value.errorMessage == null) {
        state.value = state.value.copyWith(
          noticeMessage: 'Synced purchases with Google Play and your account.',
        );
      }
    } catch (err) {
      state.value = state.value.copyWith(
        errorMessage: AccountService.friendlyErrorMessage(err),
      );
    } finally {
      state.value = state.value.copyWith(restoring: false);
    }
  }

  /// Processes incoming purchase updates from Google Play or unit tests.
  Future<void> handlePurchaseUpdatesForTest(
    List<PurchaseDetails> purchases,
  ) => _onPurchaseUpdates(purchases);

  Future<void> _onPurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      await _processSinglePurchase(purchase);
    }
  }

  Future<void> _processSinglePurchase(PurchaseDetails purchase) async {
    switch (purchase.status) {
      case PurchaseStatus.pending:
        state.value = state.value.copyWith(
          purchasePending: true,
          activeProductId: purchase.productID,
          noticeMessage: 'Waiting for Google Play payment confirmation...',
          clearError: true,
        );
        return;

      case PurchaseStatus.canceled:
        state.value = state.value.copyWith(
          purchasePending: false,
          clearActiveProduct: true,
          noticeMessage: 'Purchase canceled.',
          clearError: true,
        );
        return;

      case PurchaseStatus.error:
        final message = purchase.error?.message.trim().isNotEmpty == true
            ? purchase.error!.message
            : 'Google Play could not complete the purchase.';
        state.value = state.value.copyWith(
          purchasePending: false,
          clearActiveProduct: true,
          errorMessage: message,
        );
        if (purchase.pendingCompletePurchase && isSupportedPlatform) {
          await _iap.completePurchase(purchase).catchError((Object _) {});
        }
        return;

      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        await _verifyAndFinalizePurchase(purchase);
        return;
    }
  }

  Future<void> _verifyAndFinalizePurchase(PurchaseDetails purchase) async {
    final account = AccountService.instance.state.value;
    if (!account.isSignedIn) {
      _deferredPurchases.add(purchase);
      state.value = state.value.copyWith(
        purchasePending: false,
        clearActiveProduct: true,
        noticeMessage:
            'Sign in or create an account to save your Google Play purchase.',
      );
      return;
    }

    final token = purchase.verificationData.serverVerificationData;
    if (token.isEmpty) {
      state.value = state.value.copyWith(
        purchasePending: false,
        clearActiveProduct: true,
        errorMessage: 'Missing Google Play purchase token for verification.',
      );
      return;
    }

    final dedupeKey = '${purchase.productID}:$token';
    if (!_inFlightTokens.add(dedupeKey)) {
      return;
    }

    try {
      final result = await AccountService.instance.verifyPlayPurchase(
        productId: purchase.productID,
        purchaseToken: token,
        orderId: purchase.purchaseID,
      );

      final offer = StoreOfferCatalog.byId(purchase.productID);
      if (isSupportedPlatform) {
        if (offer?.isCoin == true) {
          try {
            final androidAddition =
                _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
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
    debugIsAvailableOverride = null;
    debugQueryProductsOverride = null;
    debugLaunchPurchaseOverride = null;
    debugRestoreOverride = null;
    state.value = const BillingState();
  }
}
