import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'analytics_service.dart';

/// All AdMob logic in one place.
///
/// Money comes from two placements:
///  * Rewarded ads, which the player chooses to watch: revive after the last
///    life, and double coins at game over. These pay the most and players
///    don't resent them.
///  * An interstitial between runs, capped so it shows at most every
///    [_interstitialEveryNRuns] game overs and never within
///    [_interstitialCooldown] of the previous one.
///
/// Ads are never shown in the middle of play: AdMob policy forbids
/// interstitials that interrupt gameplay, and they drive players away.
class AdService {
  AdService._();
  static final AdService instance = AdService._();

  // ---------------------------------------------------------------- Ad units
  // Debug builds always use Google's public TEST units, so testing on your
  // own phone never touches real ads (clicking your own real ads can get the
  // AdMob account banned). Release builds use the real units.
  static const String _testRewardedUnitId =
      'ca-app-pub-3940256099942544/5224354917';
  static const String _testInterstitialUnitId =
      'ca-app-pub-3940256099942544/1033173712';

  static const String _realRewardedUnitId =
      'ca-app-pub-9383091777642428/3922587265';
  static const String _realInterstitialUnitId =
      'ca-app-pub-9383091777642428/7639998354';

  static const String _rewardedUnitId =
      kReleaseMode ? _realRewardedUnitId : _testRewardedUnitId;
  static const String _interstitialUnitId =
      kReleaseMode ? _realInterstitialUnitId : _testInterstitialUnitId;

  static const int _interstitialEveryNRuns = 3;
  static const Duration _interstitialCooldown = Duration(minutes: 2);

  bool _canRequestAds = false;
  RewardedAd? _rewarded;
  InterstitialAd? _interstitial;
  bool _loadingRewarded = false;
  bool _loadingInterstitial = false;
  int _runsSinceInterstitial = 0;
  DateTime _lastFullScreenAd = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isRewardedReady => _rewarded != null;

  /// Collects GDPR/UMP consent where required, then starts the SDK and
  /// preloads ads. Safe to call without awaiting: the game doesn't wait on it.
  Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    final completer = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        await ConsentForm.loadAndShowConsentFormIfRequired((formError) {
          if (formError != null) {
            debugPrint('Consent form error: ${formError.message} '
                '(${formError.errorCode})');
          }
        });
        completer.complete();
      },
      (formError) {
        debugPrint('Consent info update error: ${formError.message} '
            '(${formError.errorCode})');
        // Consent from an earlier launch may still allow ads.
        completer.complete();
      },
    );
    await completer.future;
    await _startAdsIfAllowed();
  }

  bool _sdkStarted = false;

  Future<void> _startAdsIfAllowed() async {
    _canRequestAds = await ConsentInformation.instance.canRequestAds();
    if (!_canRequestAds) return;
    if (!_sdkStarted) {
      _sdkStarted = true;
      await MobileAds.instance.initialize();
    }
    _loadRewarded();
    _loadInterstitial();
  }

  // ------------------------------------------------------ Privacy options

  /// True when the player is in a region (such as the EU) where Google
  /// requires a way to change their ad consent later. The Settings screen
  /// shows a "Privacy choices" button only then.
  Future<bool> isPrivacyOptionsRequired() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      final status =
          await ConsentInformation.instance.getPrivacyOptionsRequirementStatus();
      return status == PrivacyOptionsRequirementStatus.required;
    } catch (e) {
      debugPrint('Privacy options status error: $e');
      return false;
    }
  }

  /// Re-opens the consent form so the player can change their choice.
  Future<void> showPrivacyOptionsForm() async {
    if (!await isPrivacyOptionsRequired()) return;
    final done = Completer<void>();
    ConsentForm.showPrivacyOptionsForm((formError) {
      if (formError != null) {
        debugPrint('Privacy options form error: ${formError.message} '
            '(${formError.errorCode})');
      }
      done.complete();
    });
    await done.future;
    // The choice may now allow (or stop) ads.
    await _startAdsIfAllowed();
  }

  // ------------------------------------------------------------- Rewarded

  void _loadRewarded() {
    if (!_canRequestAds || _rewarded != null || _loadingRewarded) return;
    _loadingRewarded = true;
    RewardedAd.load(
      adUnitId: _rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewarded = ad;
          _loadingRewarded = false;
        },
        onAdFailedToLoad: (error) {
          _loadingRewarded = false;
          debugPrint('Rewarded failed to load: $error');
          // Try again later rather than hammering the network.
          Future.delayed(const Duration(seconds: 30), _loadRewarded);
        },
      ),
    );
  }

  /// Shows a rewarded ad. Completes with true only if the player watched it
  /// to the end and earned the reward. [placement] is for analytics.
  Future<bool> showRewarded(String placement) async {
    final ad = _rewarded;
    if (ad == null) {
      _loadRewarded();
      return false;
    }
    _rewarded = null;

    final result = Completer<bool>();
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _lastFullScreenAd = DateTime.now();
        _loadRewarded();
        if (!result.isCompleted) result.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _loadRewarded();
        if (!result.isCompleted) result.complete(false);
      },
    );
    AnalyticsService.instance.logAd('rewarded_shown', placement);
    await ad.show(onUserEarnedReward: (_, __) {
      earned = true;
      AnalyticsService.instance.logAd('rewarded_earned', placement);
    });
    return result.future;
  }

  // --------------------------------------------------------- Interstitial

  void _loadInterstitial() {
    if (!_canRequestAds || _interstitial != null || _loadingInterstitial) {
      return;
    }
    _loadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: _interstitialUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          _loadingInterstitial = false;
        },
        onAdFailedToLoad: (error) {
          _loadingInterstitial = false;
          debugPrint('Interstitial failed to load: $error');
          Future.delayed(const Duration(seconds: 60), _loadInterstitial);
        },
      ),
    );
  }

  /// Call when a run ends. Shows an interstitial only if the frequency cap
  /// allows and the player didn't just watch a rewarded ad this run.
  /// Completes when the ad is closed (or immediately if none is shown).
  Future<void> maybeShowInterstitial({required bool watchedRewardThisRun}) {
    _runsSinceInterstitial++;
    final ad = _interstitial;
    final cooledDown =
        DateTime.now().difference(_lastFullScreenAd) > _interstitialCooldown;
    if (ad == null ||
        watchedRewardThisRun ||
        !cooledDown ||
        _runsSinceInterstitial < _interstitialEveryNRuns) {
      _loadInterstitial();
      return Future.value();
    }

    _interstitial = null;
    _runsSinceInterstitial = 0;
    final done = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _lastFullScreenAd = DateTime.now();
        _loadInterstitial();
        if (!done.isCompleted) done.complete();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _loadInterstitial();
        if (!done.isCompleted) done.complete();
      },
    );
    AnalyticsService.instance.logAd('interstitial_shown', 'run_end');
    ad.show();
    return done.future;
  }
}
