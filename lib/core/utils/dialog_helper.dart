import 'dart:async';

import '../widgets/gameplay_banner_space.dart';
import 'package:flutter/material.dart';
import '../../services/account_service.dart';
import '../../services/ad_service.dart';
import '../../services/coin_wallet.dart';
import '../../screens/store_screen.dart';
import 'connectivity_helper.dart';

/// Helper class for common dialog operations
class DialogHelper {
  static Future<bool> showRestartConfirmation(
    BuildContext context, {
    String title = 'Restart game?',
    String message = 'Start the current round over?',
    String confirmLabel = 'Restart',
    bool preserveBanner = true,
  }) async {
    final confirmed = await showGameplayDialog<bool>(
      context: context,
      preserveBanner: preserveBanner,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  static Future<bool> showRewardPrompt(
    BuildContext context, {
    bool preserveBanner = true,
    String? initialChoice,
    String gameId = 'unknown',
    String reason = 'reward',
    String title = 'Get a hint',
    String message = 'Watch an ad to unlock a hint.',
  }) async {
    if (_rewardOpen) return false;
    _rewardOpen = true;
    try {
      final wallet = CoinWallet.instance;
      if (initialChoice == null) await wallet.load();
      var unavailable = false;
      while (true) {
        if (!context.mounted) return false;
        String? choice = initialChoice;
        choice ??= await showGameplayDialog<String>(
          preserveBanner: preserveBanner,
          gameId: gameId,
          context: context,
          builder: (dialog) => ValueListenableBuilder<int>(
            valueListenable: AdService.instance.passRevision,
            builder: (_, revision, child) {
              final adsAllowed = AdService.instance.isRemoteAdsEnabled;
              return AlertDialog(
                scrollable: true,
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                title: Text(unavailable ? 'No ad available' : title),
                content: Text(
                  unavailable
                      ? 'You can spend coins to get this reward.'
                      : !adsAllowed
                      ? message.replaceFirst(
                          RegExp(r'^Watch an ad( or spend 5 coins)? to '),
                          'Spend 5 coins to ',
                        )
                      : message.replaceFirst(
                          'Watch an ad to ',
                          'Watch an ad or spend 5 coins to ',
                        ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Cancel'),
                  ),
                  OutlinedButton(
                    style: _coinButtonStyle,
                    onPressed: () => Navigator.pop(dialog, 'coins'),
                    child: const RewardCoinLabel(),
                  ),
                  if (!unavailable && adsAllowed)
                    FilledButton.icon(
                      onPressed: () => Navigator.pop(dialog, 'ad'),
                      icon: const Icon(Icons.ondemand_video),
                      label: const Text('Watch ad'),
                    ),
                ],
              );
            },
          ),
        );
        initialChoice = null;
        if (choice == null || !context.mounted) return false;
        // Block replay, navigation and board changes until the original action
        // can receive its reward, including during the connectivity check.
        final navigator = Navigator.of(context);
        final progress = _rewardProgress(
          context,
          preserveBanner: preserveBanner,
          gameId: gameId,
          watchingAd: choice == 'ad',
        );
        unawaited(navigator.push(progress));
        CoinSpendOutcome? failure;
        try {
          final online = await ConnectivityHelper.hasInternet();
          if (!context.mounted) return false;
          if (online && choice == 'ad') {
            final ads = AdService.instance;
            if (await ads.showRewardedAd()) return true;
            if (await ConnectivityHelper.hasInternet()) {
              unavailable = true;
              await wallet.load();
              continue;
            }
          } else if (online) {
            failure = await wallet.spendCoins(gameId: gameId, reason: reason);
            if (failure.succeeded) return true;
          }
        } finally {
          if (navigator.mounted && progress.isActive) {
            navigator.removeRoute(progress);
          }
        }
        if (!context.mounted) return false;

        if (failure == null || failure.status == CoinSpendStatus.offline) {
          await showGameplayDialog<void>(
            context: context,
            preserveBanner: preserveBanner,
            builder: (dialog) => AlertDialog(
              scrollable: true,
              title: const Text('Internet connection needed'),
              content: Text(
                failure?.message ??
                    'Connect to Wi-Fi or mobile data, then try again to watch an ad or spend coins.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
          return false;
        }

        if (failure.status == CoinSpendStatus.error) {
          await showGameplayDialog<void>(
            context: context,
            preserveBanner: preserveBanner,
            builder: (dialog) => AlertDialog(
              scrollable: true,
              title: const Text('Could not spend coins'),
              content: Text(failure?.message ?? 'Please try again when ready.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
          return false;
        }

        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const StoreScreen(openAtCoins: true),
          ),
        );
        return false;
      }
    } finally {
      _rewardOpen = false;
    }
  }

  static DialogRoute<void> _rewardProgress(
    BuildContext context, {
    required bool preserveBanner,
    required String gameId,
    required bool watchingAd,
  }) {
    return DialogRoute<void>(
      context: context,
      useSafeArea: !preserveBanner,
      barrierColor: preserveBanner ? Colors.transparent : Colors.black54,
      barrierDismissible: false,
      builder: (dialogContext) {
        final card = PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(width: 16),
                Flexible(
                  child: Text(
                    watchingAd ? 'Loading ad...' : 'Spending 5 coins…',
                  ),
                ),
              ],
            ),
          ),
        );
        if (!preserveBanner) return card;
        return buildGameplayDialogBackdrop(
          dialogContext: dialogContext,
          gameId: gameId,
          barrierDismissible: false,
          child: card,
        );
      },
    );
  }

  static bool _rewardOpen = false;
  static bool get rewardInProgress => _rewardOpen;

  /// Show exit game confirmation dialog
  /// Returns true if user confirms exit, false otherwise
  static Future<bool> showExitConfirmation(
    BuildContext context, {
    String message =
        'Are you sure you want to exit? Your progress will be lost.',
  }) async {
    final result = await showGameplayDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          scrollable: true,
          title: const Text('Exit Game?'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Exit', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }
}

final _coinButtonStyle = OutlinedButton.styleFrom(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  minimumSize: const Size(0, 40),
  tapTargetSize: MaterialTapTargetSize.padded,
);

class RewardCoinLabel extends StatelessWidget {
  const RewardCoinLabel({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: CoinWallet.instance.balance,
    builder: (_, balance, child) => Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('Spend 5 coins ('),
        const Icon(Icons.monetization_on, size: 16, color: Colors.amber),
        Text(' $balance)'),
      ],
    ),
  );
}

class ContinueRewardButtons extends StatelessWidget {
  const ContinueRewardButtons({
    super.key,
    required this.onReward,
    this.inline = false,
    this.adStyle,
    this.gameId = 'unknown',
    this.reason = 'continue_round',
  });
  final VoidCallback onReward;
  final bool inline;
  final ButtonStyle? adStyle;
  final String gameId;
  final String reason;
  @override
  Widget build(BuildContext context) {
    Future<void> choose(String choice) async {
      if (await DialogHelper.showRewardPrompt(
            context,
            initialChoice: choice,
            gameId: gameId,
            reason: reason,
          ) &&
          context.mounted) {
        onReward();
      }
    }

    return ValueListenableBuilder<int>(
      valueListenable: AdService.instance.passRevision,
      builder: (context, _, child) {
        if (inline) {
          const style = ButtonStyle(
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 8),
            ),
          );
          return Row(
            spacing: 8,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (AdService.instance.isRemoteAdsEnabled)
                Flexible(
                  flex: 2,
                  child: FilledButton.tonal(
                    style: style,
                    onPressed: () => choose('ad'),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Watch ad to continue'),
                    ),
                  ),
                ),
              Flexible(
                flex: 3,
                child: OutlinedButton(
                  style: style,
                  onPressed: () => choose('coins'),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: RewardCoinLabel(),
                  ),
                ),
              ),
            ],
          );
        }
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            if (AdService.instance.isRemoteAdsEnabled)
              FilledButton.tonalIcon(
                style: adStyle,
                onPressed: () => choose('ad'),
                icon: const Icon(Icons.ondemand_video),
                label: const Text('Watch ad to continue'),
              ),
            OutlinedButton(
              style: _coinButtonStyle,
              onPressed: () => choose('coins'),
              child: const RewardCoinLabel(),
            ),
          ],
        );
      },
    );
  }
}
