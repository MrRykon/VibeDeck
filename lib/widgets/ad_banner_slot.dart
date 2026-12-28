import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../services/ad_manager.dart';
import '../theme/vibe_theme.dart';

/// Pinned bottom banner ad slot designed strictly for the Home Hub screen.
///
/// Renders a live AdMob [AdWidget] once the SDK loads on Android/iOS, or a
/// stable 52px placeholder bar when running in tests or unsupported platforms.
class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({super.key});

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    AdManager.instance.addListener(_handleSdkReady);
    _loadBannerIfNeeded();
  }

  void _handleSdkReady() {
    if (!mounted) return;
    _loadBannerIfNeeded();
  }

  void _loadBannerIfNeeded() {
    if (_bannerAd != null || !AdManager.instance.isSdkInitialized) return;
    _bannerAd = AdManager.instance.createHomeBannerAd(
      onLoaded: (ad) {
        if (!mounted) {
          ad.dispose();
          return;
        }
        setState(() {
          _bannerAd = ad as BannerAd;
          _isLoaded = true;
        });
      },
      onFailed: (ad, error) {
        if (!mounted) return;
        setState(() {
          _bannerAd = null;
          _isLoaded = false;
        });
      },
    );
  }

  @override
  void dispose() {
    AdManager.instance.removeListener(_handleSdkReady);
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loadedBanner = _bannerAd;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Container(
          height: 58,
          width: double.infinity,
          decoration: BoxDecoration(
            color: VibeColors.bgDeep,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: VibeColors.surfaceLight,
              width: VibeTheme.cartoonBorderWidth,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.center,
          child: _isLoaded && loadedBanner != null
              ? SizedBox(
                  width: loadedBanner.size.width.toDouble(),
                  height: loadedBanner.size.height.toDouble(),
                  child: AdWidget(ad: loadedBanner),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: VibeColors.warmGold.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: VibeColors.warmGold,
                            width: 1.5,
                          ),
                        ),
                        child: const Text(
                          'AD',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: VibeColors.warmGold,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'ADMOB TEST BANNER SLOT',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: VibeColors.textMuted,
                              letterSpacing: 0.9,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
