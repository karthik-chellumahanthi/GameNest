import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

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

/// Centralized AdMob banner and rewarded ad service for Android.
class AdService {
  AdService._();

  static final AdService instance = AdService._();

  final ValueNotifier<bool> _bannersEnabled = ValueNotifier<bool>(true);
  ValueListenable<bool> get bannersEnabled => _bannersEnabled;

  Future<bool>? _initFuture;
  bool _consentChecked = false;
  bool _canRequestAds = false;
  bool _sdkInitialized = false;

  RewardedAd? _rewardedAd;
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
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android && !_isWidgetTest;

  bool get isShowingFullScreenAd =>
      debugIsShowingAdOverride ?? _isShowingFullScreenAd;

  bool get hasReadyRewardedAd =>
      debugReadyRewardedOverride ?? (_rewardedAd != null);

  bool get canAttemptRewardedLoad =>
      debugShowRewardedOverride == null &&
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

  /// Ensures UMP consent status and the Google Mobile Ads SDK are initialized.
  Future<bool> ensureInitialized() async {
    if (!isSupported) return false;
    if (_sdkInitialized && _canRequestAds) return true;
    return await (_initFuture ??= _initializeInternal().whenComplete(() {
      _initFuture = null;
    }));
  }

  Future<bool> _initializeInternal() async {
    if (!isSupported) return false;
    try {
      if (!_consentChecked) {
        await _requestConsentUpdate().timeout(
          const Duration(seconds: 5),
          onTimeout: () {},
        );
      }
      _canRequestAds = await ConsentInformation.instance.canRequestAds();
      if (!_canRequestAds) return false;

      if (!_sdkInitialized) {
        await MobileAds.instance.initialize();
        _sdkInitialized = true;
      }
      unawaited(preloadRewardedAd());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _requestConsentUpdate() {
    final completer = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () {
        ConsentForm.loadAndShowConsentFormIfRequired((_) {
          _consentChecked = true;
          if (!completer.isCompleted) completer.complete();
        });
      },
      (_) {
        if (!completer.isCompleted) completer.complete();
      },
    );
    return completer.future;
  }

  /// Preloads a rewarded ad if one is not already cached or loading.
  Future<RewardedAd?> preloadRewardedAd({
    Duration timeout = const Duration(seconds: 4),
  }) {
    if (_rewardedAd != null) return Future<RewardedAd?>.value(_rewardedAd);
    if (!isSupported) return Future<RewardedAd?>.value(null);
    final load = _rewardedLoadFuture ??= _loadRewardedAd();
    return load.timeout(timeout, onTimeout: () => null);
  }

  Future<RewardedAd?> _loadRewardedAd() async {
    final adUnitId = rewardedAdUnitId;
    if (adUnitId == null || !await ensureInitialized()) {
      _rewardedLoadFuture = null;
      return null;
    }

    final completer = Completer<RewardedAd?>();
    try {
      await RewardedAd.load(
        adUnitId: adUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _rewardedLoadFuture = null;
            if (_rewardedAd != null) {
              ad.dispose();
            } else {
              _rewardedAd = ad;
            }
            if (!completer.isCompleted) completer.complete(_rewardedAd);
          },
          onAdFailedToLoad: (_) {
            _rewardedLoadFuture = null;
            if (!completer.isCompleted) completer.complete(null);
          },
        ),
      );
    } catch (_) {
      _rewardedLoadFuture = null;
      if (!completer.isCompleted) completer.complete(null);
    }
    return completer.future;
  }

  /// Shows a rewarded ad and resolves `true` only if the user earns the reward.
  Future<bool> showRewardedAd() async {
    final override = debugShowRewardedOverride;
    if (override != null) return override();

    if (!isSupported || _isShowingFullScreenAd) return false;
    if (!await ensureInitialized()) return false;

    final ad = _rewardedAd ?? await preloadRewardedAd();
    if (ad == null) return false;
    if (identical(_rewardedAd, ad)) {
      _rewardedAd = null;
    }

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
    _isShowingFullScreenAd = false;
    _consentChecked = false;
    _canRequestAds = false;
    _sdkInitialized = false;
    _initFuture = null;
    _rewardedLoadFuture = null;
    _rewardedAd?.dispose();
    _rewardedAd = null;
  }
}

/// Persistent banner ad widget rendered inside [GameplayBannerSpace].
class GameplayBannerAd extends StatefulWidget {
  const GameplayBannerAd({
    super.key,
    this.maxHeight = gameplayBannerSlotHeight,
  });

  final double maxHeight;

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

  @override
  void initState() {
    super.initState();
    AdService.instance.bannersEnabled.addListener(_onBannerToggleChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadIfNeeded();
  }

  void _onBannerToggleChanged() {
    if (!AdService.instance.bannersEnabled.value) {
      _disposeBanner();
      if (mounted) setState(() {});
    } else {
      _loadedWidth = null;
      _loadedOrientation = null;
      _loadIfNeeded();
    }
  }

  void _disposeBanner() {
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
    if (!service.isSupported || !service.bannersEnabled.value) return;

    final media = MediaQuery.of(context);
    final width = media.size.width.truncate();
    final orientation = media.orientation;
    if (width <= 0) return;
    if (_loadedWidth == width && _loadedOrientation == orientation) return;

    _loadedWidth = width;
    _loadedOrientation = orientation;
    _disposeBanner();
    unawaited(_loadBanner(_loadGeneration, width));
  }

  Future<void> _loadBanner(int generation, int width) async {
    final service = AdService.instance;
    final unitId = service.bannerAdUnitId;
    if (unitId == null || !await service.ensureInitialized()) return;
    if (!mounted ||
        generation != _loadGeneration ||
        !service.bannersEnabled.value) {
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
              !service.bannersEnabled.value) {
            await ad.dispose();
            return;
          }
          final loadedAd = ad as BannerAd;
          final platformSize = await loadedAd.getPlatformAdSize();
          if (!mounted ||
              generation != _loadGeneration ||
              !service.bannersEnabled.value) {
            await loadedAd.dispose();
            return;
          }
          final actual = platformSize ?? loadedAd.size;
          if (actual.height > widget.maxHeight) {
            await loadedAd.dispose();
            return;
          }
          setState(() {
            _bannerAd = loadedAd;
            _displaySize = actual;
            _isLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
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
    _disposeBanner();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = AdService.instance;
    if (!service.bannersEnabled.value) {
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
