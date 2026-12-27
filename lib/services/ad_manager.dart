import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Centralized Google AdMob helper for VibeDeck.
///
/// Uses Google's official test Ad Unit IDs out of the box so ads render safely
/// during development. Replace the `TODO(AdMob)` values before shipping.
class AdManager extends ChangeNotifier {
  AdManager._();

  static final AdManager instance = AdManager._();

  // Official Google AdMob TEST Ad Unit IDs.
  // TODO(AdMob): Replace with your real Android Ad Unit IDs before release.
  static const String androidBannerAdUnitId =
      'ca-app-pub-3940256099942544/6300978111';
  static const String androidInterstitialAdUnitId =
      'ca-app-pub-3940256099942544/1033173712';
  static const String androidRewardedAdUnitId =
      'ca-app-pub-3940256099942544/5224354917';

  // TODO(AdMob): Replace with your real iOS Ad Unit IDs before release.
  static const String iosBannerAdUnitId =
      'ca-app-pub-3940256099942544/2934735716';
  static const String iosInterstitialAdUnitId =
      'ca-app-pub-3940256099942544/4411468910';
  static const String iosRewardedAdUnitId =
      'ca-app-pub-3940256099942544/1712485313';

  /// Minimum cooldown between interstitial ads after completed matches.
  static const Duration interstitialCooldown = Duration(minutes: 3);

  /// Minimum number of completed matches before showing another interstitial.
  static const int minMatchesBetweenAds = 2;

  bool _isSdkInitialized = false;
  InterstitialAd? _interstitialAd;
  RewardedAd? _rewardedAd;
  bool _isLoadingInterstitial = false;
  bool _isLoadingRewarded = false;

  DateTime? _lastInterstitialShownAt;
  int _completedMatchesSinceLastAd = 0;

  bool get isSdkInitialized => _isSdkInitialized;
  bool get isInterstitialReady => _interstitialAd != null;
  bool get isRewardedReady => _rewardedAd != null;
  bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  String get bannerAdUnitId => defaultTargetPlatform == TargetPlatform.iOS
      ? iosBannerAdUnitId
      : androidBannerAdUnitId;

  String get interstitialAdUnitId => defaultTargetPlatform == TargetPlatform.iOS
      ? iosInterstitialAdUnitId
      : androidInterstitialAdUnitId;

  String get rewardedAdUnitId => defaultTargetPlatform == TargetPlatform.iOS
      ? iosRewardedAdUnitId
      : androidRewardedAdUnitId;

  /// Initializes Google Mobile Ads on Android/iOS and preloads break/reward ads.
  Future<void> initialize() async {
    if (!isSupportedPlatform || _isSdkInitialized) return;
    try {
      await MobileAds.instance.initialize();
      _isSdkInitialized = true;
      notifyListeners();
      preloadInterstitial();
      preloadRewarded();
    } catch (error) {
      debugPrint('AdManager init skipped: $error');
    }
  }

  /// Creates a BannerAd for the Home Hub only (never shown over game boards).
  BannerAd? createHomeBannerAd({
    required void Function(Ad ad) onLoaded,
    required void Function(Ad ad, LoadAdError error) onFailed,
  }) {
    if (!_isSdkInitialized || !isSupportedPlatform) return null;
    final banner = BannerAd(
      adUnitId: bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: onLoaded,
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          onFailed(ad, error);
        },
      ),
    );
    banner.load();
    return banner;
  }

  /// Preloads an interstitial ad for natural match-end breaks.
  void preloadInterstitial() {
    if (!_isSdkInitialized ||
        !isSupportedPlatform ||
        _interstitialAd != null ||
        _isLoadingInterstitial) {
      return;
    }
    _isLoadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialAd = ad;
          _isLoadingInterstitial = false;
        },
        onAdFailedToLoad: (error) {
          debugPrint('Interstitial load failed: $error');
          _interstitialAd = null;
          _isLoadingInterstitial = false;
        },
      ),
    );
  }

  /// Testable cooldown check so interstitials never spam after every round.
  bool isInterstitialAllowed({required DateTime now}) {
    if (_lastInterstitialShownAt == null) {
      return true;
    }
    final elapsed = now.difference(_lastInterstitialShownAt!);
    return elapsed >= interstitialCooldown &&
        _completedMatchesSinceLastAd >= minMatchesBetweenAds;
  }

  /// Marks a completed match and records whether an interstitial should fire.
  ///
  /// Exposed for unit testing cooldown behavior without hitting native channels.
  @visibleForTesting
  bool evaluateAndMarkMatchBreak({required DateTime now}) {
    _completedMatchesSinceLastAd += 1;
    final allowed = isInterstitialAllowed(now: now);
    if (allowed) {
      _lastInterstitialShownAt = now;
      _completedMatchesSinceLastAd = 0;
    }
    return allowed;
  }

  @visibleForTesting
  void resetInterstitialTracking() {
    _lastInterstitialShownAt = null;
    _completedMatchesSinceLastAd = 0;
  }

  /// Shows an interstitial ad only at natural match-end breaks when cooldown passes.
  Future<bool> showInterstitialOnMatchBreak({DateTime? now}) async {
    final timestamp = now ?? DateTime.now();
    _completedMatchesSinceLastAd += 1;
    if (!isInterstitialAllowed(now: timestamp)) {
      preloadInterstitial();
      return false;
    }

    final ad = _interstitialAd;
    if (!_isSdkInitialized || ad == null) {
      preloadInterstitial();
      return false;
    }

    _interstitialAd = null;
    _lastInterstitialShownAt = timestamp;
    _completedMatchesSinceLastAd = 0;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        preloadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('Interstitial show failed: $error');
        ad.dispose();
        preloadInterstitial();
      },
    );

    await ad.show();
    return true;
  }

  /// Preloads a rewarded ad for future optional cosmetic unlocks.
  void preloadRewarded() {
    if (!_isSdkInitialized ||
        !isSupportedPlatform ||
        _rewardedAd != null ||
        _isLoadingRewarded) {
      return;
    }
    _isLoadingRewarded = true;
    RewardedAd.load(
      adUnitId: rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedAd = ad;
          _isLoadingRewarded = false;
        },
        onAdFailedToLoad: (error) {
          debugPrint('Rewarded load failed: $error');
          _rewardedAd = null;
          _isLoadingRewarded = false;
        },
      ),
    );
  }

  /// Ready-to-use rewarded ad hook (e.g., unlocking extra avatars or tile skins).
  Future<bool> showRewardedAd({
    required void Function(int amount, String type) onRewardEarned,
  }) async {
    final ad = _rewardedAd;
    if (!_isSdkInitialized || ad == null) {
      preloadRewarded();
      return false;
    }

    _rewardedAd = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        preloadRewarded();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('Rewarded show failed: $error');
        ad.dispose();
        preloadRewarded();
      },
    );

    await ad.show(
      onUserEarnedReward: (adWithoutView, reward) {
        onRewardEarned(reward.amount.toInt(), reward.type);
      },
    );
    return true;
  }
}
