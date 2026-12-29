import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../models/account_models.dart';
import 'ad_privacy.dart';

/// Controls banner slot maximum height in logical pixels so loaded banners
/// fit cleanly inside [GameplayBannerSpace].
const double gameplayBannerSlotHeight = 108.0;

// Keep false until you publish to the Google Play Production track.
// Flip to true (or pass --dart-define=USE_LIVE_ADS=true) for Production builds.
const bool _allowLiveAdsInRelease = false;
const bool _forceLiveAds = bool.fromEnvironment('USE_LIVE_ADS');

// Live Android AdMob unit IDs.
const String _androidLiveBannerAdUnitId =
    'ca-app-pub-9067768717177194/5462390170';
const String _androidLiveRewardedAdUnitId =
    'ca-app-pub-9067768717177194/3069382318';

// Official Google Mobile Ads Android sample ad unit IDs for debug & closed testing.
const String _androidTestBannerAdUnitId =
    'ca-app-pub-3940256099942544/9214589741';
const String _androidTestRewardedAdUnitId =
    'ca-app-pub-3940256099942544/5224354917';

/// Google expires rewarded ads after an hour. Refresh a little early, and
/// check age again on use in case Android suspended our timer.
class RewardedAdCache {
  RewardedAdCache(this.onExpired, {this.now = DateTime.now});

  static const lifetime = Duration(minutes: 55);
  final VoidCallback onExpired;
  final DateTime Function() now;
  RewardedAd? _ad;
  DateTime? _loadedAt;
  Timer? _expiry;

  RewardedAd? get current {
    if (_ad == null) return null;
    final age = now().difference(_loadedAt!);
    if (age.isNegative || age >= lifetime) clear();
    return _ad;
  }

  void put(RewardedAd ad) {
    clear();
    _ad = ad;
    _loadedAt = now();
    _expiry = Timer(lifetime, () {
      clear();
      onExpired();
    });
  }

  RewardedAd? take() {
    final ad = current;
    _expiry?.cancel();
    _expiry = null;
    _ad = null;
    _loadedAt = null;
    return ad;
  }

  void clear() {
    _expiry?.cancel();
    _expiry = null;
    unawaited(_ad?.dispose());
    _ad = null;
    _loadedAt = null;
  }
}

/// Centralized AdMob banner and rewarded ad service for Android.
class AdService {
  AdService._();

  static final AdService instance = AdService._();

  final ValueNotifier<bool> _bannersEnabled = ValueNotifier<bool>(true);
  ValueListenable<bool> get bannersEnabled => _bannersEnabled;

  final ValueNotifier<int> _passRevision = ValueNotifier<int>(0);
  ValueListenable<int> get passRevision => _passRevision;

  AdFreePassState _activePass = AdFreePassState.empty;
  PassPolicy _passPolicy = PassPolicy.allowAll;
  bool _remoteAdsEnabled = true;
  String? _activeGameId;

  bool get isRemoteAdsEnabled => _remoteAdsEnabled;

  String? get activeGameId => _activeGameId;

  Future<bool>? _initFuture;
  bool _sdkInitialized = false;

  final _privacy = AdPrivacy();
  ValueListenable<bool> get privacyOptionsRequired => _privacy.optionsRequired;
  bool _editingPrivacy = false;
  int _rewardGeneration = 0;
  AppLifecycleListener? _lifecycle;
  late final _rewarded = RewardedAdCache(_refreshWhileActive);
  Future<RewardedAd?>? _rewardedLoadFuture;
  bool _isShowingFullScreenAd = false;

  @visibleForTesting
  Future<bool> Function()? debugShowRewardedOverride;

  @visibleForTesting
  WidgetBuilder? debugBannerBuilder;

  @visibleForTesting
  bool? debugReadyRewardedOverride;

  @visibleForTesting
  bool? debugIsShowingAdOverride;

  static bool get useLiveAdUnits =>
      _forceLiveAds || (kReleaseMode && _allowLiveAdsInRelease);

  bool get _isWidgetTest => WidgetsBinding.instance.runtimeType
      .toString()
      .endsWith('TestWidgetsFlutterBinding');

  /// Whether real Mobile Ads SDK calls are supported in the current runtime.
  bool get isSupported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !_isWidgetTest;

  bool get isShowingFullScreenAd =>
      debugIsShowingAdOverride ?? _isShowingFullScreenAd;

  bool get hasReadyRewardedAd =>
      debugReadyRewardedOverride ?? (_rewarded.current != null);

  bool get canAttemptRewardedLoad =>
      debugShowRewardedOverride == null &&
      _remoteAdsEnabled &&
      isSupported &&
      !hasReadyRewardedAd &&
      !_isShowingFullScreenAd;

  String? get bannerAdUnitId {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    return useLiveAdUnits
        ? _androidLiveBannerAdUnitId
        : _androidTestBannerAdUnitId;
  }

  String? get rewardedAdUnitId {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    return useLiveAdUnits
        ? _androidLiveRewardedAdUnitId
        : _androidTestRewardedAdUnitId;
  }

  void setBannersEnabled(bool enabled) {
    if (_bannersEnabled.value != enabled) {
      _bannersEnabled.value = enabled;
    }
  }

  /// Syncs the global Remote Config `ads_enabled` toggle.
  void syncRemoteAdsEnabled(bool enabled) {
    if (_remoteAdsEnabled != enabled) {
      _remoteAdsEnabled = enabled;
      if (!enabled) {
        _discardRewarded();
      }
      _passRevision.value++;
    }
  }

  /// Syncs the current user's Ad-Free Pass entitlement and global exclusions.
  void syncPassEntitlement({
    required AdFreePassState pass,
    required PassPolicy policy,
  }) {
    _activePass = pass;
    _passPolicy = policy;
    _passRevision.value++;
  }

  /// Tracks the currently open game ID so dialogs respect per-game pass coverage.
  void setActiveGameId(String? gameId) {
    _activeGameId = gameId;
  }

  /// Returns true when banner ads should be shown for [gameId].
  bool isBannerEnabledForGame([String? gameId]) {
    if (!_bannersEnabled.value || !_remoteAdsEnabled || _editingPrivacy) {
      return false;
    }
    final target = gameId ?? _activeGameId;
    return !_activePass.coversGame(target, policy: _passPolicy);
  }

  void _discardRewarded() {
    _rewardGeneration++;
    _rewardedLoadFuture = null;
    _rewarded.clear();
  }

  void _refreshWhileActive() {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        !_editingPrivacy &&
        canAttemptRewardedLoad) {
      unawaited(preloadRewardedAd());
    }
  }

  Future<bool> showPrivacyOptions() async {
    if (_editingPrivacy || !_privacy.optionsRequired.value) return false;
    _editingPrivacy = true;
    _discardRewarded();
    _passRevision.value++;
    try {
      return await _privacy.showOptions();
    } finally {
      _editingPrivacy = false;
      _passRevision.value++;
      _refreshWhileActive();
    }
  }

  /// Do not initialize or request ads until UMP permits it.
  Future<bool> ensureInitialized() async {
    if (!isSupported || !_remoteAdsEnabled || _editingPrivacy) return false;
    return await (_initFuture ??= _initializeInternal().whenComplete(() {
      _initFuture = null;
    }));
  }

  Future<bool> _initializeInternal() async {
    if (!isSupported) return false;
    try {
      if (!await _privacy.ensureReady() ||
          !_remoteAdsEnabled ||
          _editingPrivacy) {
        return false;
      }
      if (!_sdkInitialized) {
        await MobileAds.instance.initialize();
        _sdkInitialized = true;
        _lifecycle = AppLifecycleListener(onResume: _refreshWhileActive);
        unawaited(preloadRewardedAd());
      }
      return _remoteAdsEnabled && !_editingPrivacy;
    } catch (_) {
      return false;
    }
  }

  /// Preloads a rewarded ad if one is not already cached or loading.
  Future<RewardedAd?> preloadRewardedAd({
    Duration timeout = const Duration(seconds: 4),
  }) {
    if (!_remoteAdsEnabled || _editingPrivacy || !isSupported) {
      return Future.value(null);
    }
    final cached = _rewarded.current;
    if (cached != null) return Future.value(cached);
    final generation = _rewardGeneration;
    final load = _rewardedLoadFuture ??= _loadRewardedAd(generation)
        .whenComplete(() {
          if (generation == _rewardGeneration) _rewardedLoadFuture = null;
        });
    return load.timeout(timeout, onTimeout: () => null);
  }

  Future<RewardedAd?> _loadRewardedAd(int generation) async {
    final adUnitId = rewardedAdUnitId;
    if (adUnitId == null ||
        !await ensureInitialized() ||
        generation != _rewardGeneration) {
      return null;
    }

    final completer = Completer<RewardedAd?>();
    try {
      await RewardedAd.load(
        adUnitId: adUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            if (!_remoteAdsEnabled ||
                generation != _rewardGeneration ||
                completer.isCompleted) {
              ad.dispose();
              if (!completer.isCompleted) completer.complete(null);
            } else {
              _rewarded.put(ad);
              completer.complete(ad);
            }
          },
          onAdFailedToLoad: (_) {
            if (!completer.isCompleted) completer.complete(null);
          },
        ),
      );
    } catch (_) {
      if (!completer.isCompleted) completer.complete(null);
    }
    return completer.future.timeout(
      const Duration(seconds: 60),
      onTimeout: () {
        if (!completer.isCompleted) completer.complete(null);
        return null;
      },
    );
  }

  /// Shows a rewarded ad and resolves `true` only if the user earns the reward.
  Future<bool> showRewardedAd() async {
    if (!_remoteAdsEnabled) return false;
    final override = debugShowRewardedOverride;
    if (override != null) return override();

    if (!isSupported || _isShowingFullScreenAd) {
      return false;
    }
    if (_rewarded.current == null) await preloadRewardedAd();
    if (!_remoteAdsEnabled || _editingPrivacy || _isShowingFullScreenAd) {
      return false;
    }
    final ad = _rewarded.take();
    if (ad == null) return false;

    final completer = Completer<bool>();
    var earned = false;
    _isShowingFullScreenAd = true;

    void finish(bool result) {
      _isShowingFullScreenAd = false;
      if (!completer.isCompleted) completer.complete(result);
    }

    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdShowedFullScreenContent: (_) {
        _isShowingFullScreenAd = true;
      },
      onAdDismissedFullScreenContent: (shownAd) {
        shownAd.dispose();
        unawaited(preloadRewardedAd());
        finish(earned);
      },
      onAdFailedToShowFullScreenContent: (shownAd, _) {
        shownAd.dispose();
        unawaited(preloadRewardedAd());
        finish(false);
      },
    );

    try {
      await ad.setImmersiveMode(true);
      await ad.show(
        onUserEarnedReward: (_, _) {
          earned = true;
        },
      );
    } catch (_) {
      await ad.dispose();
      unawaited(preloadRewardedAd());
      finish(false);
    }

    return completer.future;
  }

  @visibleForTesting
  void resetForTest() {
    debugShowRewardedOverride = null;
    debugBannerBuilder = null;
    debugReadyRewardedOverride = null;
    debugIsShowingAdOverride = null;
    _bannersEnabled.value = true;
    _remoteAdsEnabled = true;
    _activePass = AdFreePassState.empty;
    _passPolicy = PassPolicy.allowAll;
    _activeGameId = null;
    _passRevision.value++;
    _isShowingFullScreenAd = false;
    _sdkInitialized = false;
    _initFuture = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _discardRewarded();
  }
}

/// Persistent banner ad widget rendered inside [GameplayBannerSpace].
class GameplayBannerAd extends StatefulWidget {
  const GameplayBannerAd({
    super.key,
    this.maxHeight = gameplayBannerSlotHeight,
    this.gameId,
  });

  final double maxHeight;
  final String? gameId;

  @override
  State<GameplayBannerAd> createState() => _GameplayBannerAdState();
}

class _GameplayBannerAdState extends State<GameplayBannerAd> {
  BannerAd? _bannerAd;
  AdSize? _displaySize;
  bool _isLoaded = false;
  int? _loadedWidth;
  Orientation? _loadedOrientation;
  int _loadGeneration = 0;
  Timer? _retryTimer;
  int _retrySeconds = 10;

  void _retryLater(int generation) {
    if (!mounted || generation != _loadGeneration || _retryTimer != null) {
      return;
    }
    _retryTimer = Timer(Duration(seconds: _retrySeconds), () {
      _retryTimer = null;
      if (!mounted ||
          generation != _loadGeneration ||
          !AdService.instance.isBannerEnabledForGame(widget.gameId)) {
        return;
      }
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          ModalRoute.of(context)?.isCurrent == false ||
          !TickerMode.valuesOf(context).enabled) {
        _retryLater(generation);
        return;
      }
      _loadedWidth = null;
      _loadIfNeeded();
    });
    _retrySeconds = min(120, _retrySeconds * 2);
  }

  @override
  void initState() {
    super.initState();
    AdService.instance.bannersEnabled.addListener(_onBannerToggleChanged);
    AdService.instance.passRevision.addListener(_onBannerToggleChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadIfNeeded();
  }

  void _onBannerToggleChanged() {
    if (!AdService.instance.isBannerEnabledForGame(widget.gameId)) {
      _disposeBanner();
      _loadedWidth = null;
      _loadedOrientation = null;
      if (mounted) setState(() {});
    } else {
      _loadIfNeeded();
    }
  }

  void _disposeBanner() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _loadGeneration++;
    final previous = _bannerAd;
    _bannerAd = null;
    _displaySize = null;
    _isLoaded = false;
    if (previous != null) {
      unawaited(previous.dispose());
    }
  }

  void _loadIfNeeded() {
    final service = AdService.instance;
    if (!service.isSupported ||
        !service.isBannerEnabledForGame(widget.gameId)) {
      return;
    }

    final media = MediaQuery.of(context);
    final width = media.size.width.truncate();
    final orientation = media.orientation;
    if (width <= 0) return;
    if (_loadedWidth == width && _loadedOrientation == orientation) return;

    _loadedWidth = width;
    _loadedOrientation = orientation;
    _disposeBanner();
    final generation = _loadGeneration;
    unawaited(
      _loadBanner(generation, width).catchError((Object _) {
        _retryLater(generation);
      }),
    );
  }

  Future<void> _loadBanner(int generation, int width) async {
    final service = AdService.instance;
    final unitId = service.bannerAdUnitId;
    if (unitId == null) return;
    if (!await service.ensureInitialized()) {
      _retryLater(generation);
      return;
    }
    if (!mounted ||
        generation != _loadGeneration ||
        !service.isBannerEnabledForGame(widget.gameId)) {
      return;
    }

    final size = await _resolveBannerSize(width);
    if (size == null || !mounted || generation != _loadGeneration) return;

    late final BannerAd banner;
    banner = BannerAd(
      adUnitId: unitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) async {
          if (!mounted ||
              generation != _loadGeneration ||
              !service.isBannerEnabledForGame(widget.gameId)) {
            await ad.dispose();
            return;
          }
          final loadedAd = ad as BannerAd;
          final platformSize = await loadedAd.getPlatformAdSize();
          if (!mounted ||
              generation != _loadGeneration ||
              !service.isBannerEnabledForGame(widget.gameId)) {
            await loadedAd.dispose();
            return;
          }
          final actual = platformSize ?? loadedAd.size;
          if (actual.height > widget.maxHeight) {
            await loadedAd.dispose();
            return;
          }
          setState(() {
            _retrySeconds = 10;
            _bannerAd = loadedAd;
            _displaySize = actual;
            _isLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          _retryLater(generation);
        },
      ),
    );
    await banner.load();
  }

  Future<AdSize?> _resolveBannerSize(int width) async {
    final maxH = widget.maxHeight.toInt();
    final large = await AdSize.getLargeAnchoredAdaptiveBannerAdSize(width);
    if (large != null && large.height <= maxH && large.width <= width) {
      return large;
    }
    if (width >= AdSize.largeBanner.width &&
        AdSize.largeBanner.height <= maxH) {
      return AdSize.largeBanner;
    }
    if (width >= AdSize.banner.width && AdSize.banner.height <= maxH) {
      return AdSize.banner;
    }
    return null;
  }

  @override
  void dispose() {
    AdService.instance.bannersEnabled.removeListener(_onBannerToggleChanged);
    AdService.instance.passRevision.removeListener(_onBannerToggleChanged);
    _disposeBanner();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = AdService.instance;
    if (!service.isBannerEnabledForGame(widget.gameId)) {
      return const SizedBox.shrink();
    }
    if (service.debugBannerBuilder case final builder?) {
      return builder(context);
    }
    if (!service.isSupported || !_isLoaded || _bannerAd == null) {
      return const SizedBox.shrink();
    }
    final size = _displaySize ?? _bannerAd!.size;
    return SizedBox(
      width: size.width.toDouble(),
      height: min(widget.maxHeight, size.height.toDouble()),
      child: AdWidget(ad: _bannerAd!),
    );
  }
}
