import 'package:flutter/material.dart';

import '../../services/ad_service.dart';

const _bannerSlotHeight = gameplayBannerSlotHeight;
const _bannerGap = 8.0;

/// Wraps a dialog widget in a backdrop masked above the gameplay banner area.
Widget buildGameplayDialogBackdrop({
  required BuildContext dialogContext,
  required Widget child,
  bool barrierDismissible = true,
  String? gameId,
}) {
  final ads = AdService.instance;
  return ListenableBuilder(
    listenable: Listenable.merge([ads.bannersEnabled, ads.passRevision]),
    builder: (context, _) {
      final hasBanner = ads.isBannerEnabledForGame(gameId);
      return Padding(
        padding: EdgeInsets.only(
          bottom: hasBanner
              ? _bannerSlotHeight + _bannerGap + MediaQuery.paddingOf(context).bottom
              : 0,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: barrierDismissible
                  ? () => Navigator.of(dialogContext).maybePop()
                  : null,
              child: const ColoredBox(color: Colors.black54),
            ),
            SafeArea(bottom: !hasBanner, child: child),
          ],
        ),
      );
    },
  );
}

/// Shows a gameplay dialog without covering or dimming the gameplay banner
/// when banner ads are active for [gameId].
Future<T?> showGameplayDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool preserveBanner = true,
  String? gameId,
}) {
  return showDialog<T>(
    context: context,
    useSafeArea: !preserveBanner,
    barrierColor: preserveBanner ? Colors.transparent : null,
    barrierDismissible: barrierDismissible,
    builder: preserveBanner
        ? (dialogContext) => buildGameplayDialogBackdrop(
            dialogContext: dialogContext,
            gameId: gameId,
            barrierDismissible: barrierDismissible,
            child: Builder(builder: builder),
          )
        : builder,
  );
}

/// Reserves the banner and its gap above the system navigation area unless the
/// active Ad-Free Pass removes banners for [gameId].
class GameplayBannerSpace extends StatefulWidget {
  const GameplayBannerSpace({super.key, this.banner, this.gameId});

  /// Pass a custom widget in tests, or leave null to show the AdMob banner.
  final Widget? banner;

  /// Canonical game ID used to check Ad-Free Pass coverage.
  final String? gameId;

  @override
  State<GameplayBannerSpace> createState() => _GameplayBannerSpaceState();
}

class _GameplayBannerSpaceState extends State<GameplayBannerSpace> {
  @override
  void initState() {
    super.initState();
    AdService.instance.setActiveGameId(widget.gameId);
  }

  @override
  void didUpdateWidget(covariant GameplayBannerSpace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gameId != widget.gameId) {
      AdService.instance.setActiveGameId(widget.gameId);
    }
  }

  @override
  void dispose() {
    if (AdService.instance.activeGameId == widget.gameId &&
        widget.gameId != null) {
      AdService.instance.setActiveGameId(null);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = AdService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([
        service.bannersEnabled,
        service.passRevision,
      ]),
      builder: (context, _) {
        if (!service.isBannerEnabledForGame(widget.gameId)) {
          return const SizedBox.shrink();
        }
        final colors = Theme.of(context).colorScheme;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(top: _bannerGap),
            child: SizedBox(
              height: _bannerSlotHeight,
              width: double.infinity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  border: Border(
                    top: BorderSide(color: colors.outlineVariant),
                  ),
                ),
                child: Center(
                  child:
                      widget.banner ?? GameplayBannerAd(gameId: widget.gameId),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
