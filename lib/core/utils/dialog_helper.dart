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
  }) async {
    final confirmed = await showGameplayDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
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
      await wallet.load();
      var unavailable = false;
      while (true) {
        if (!context.mounted) return false;
        String? choice = initialChoice;
        choice ??= await showGameplayDialog<String>(
          preserveBanner: preserveBanner,
          gameId: gameId,
          context: context,
          builder: (dialog) => AlertDialog(
                title: Text(unavailable ? 'No ad available' : title),
                content: Text(
                  unavailable
                      ? 'You can spend coins to get this reward.'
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
                  if (!unavailable)
                    FilledButton.icon(
                      onPressed: () => Navigator.pop(dialog, 'ad'),
                      icon: const Icon(Icons.ondemand_video),
                      label: const Text('Watch ad'),
                    ),
                ],
              ),
            );
        initialChoice = null;
        if (choice == null || !context.mounted) return false;
        if (!await _requireInternet(context, preserveBanner) || !context.mounted) {
          return false;
        }
        if (choice == 'ad') {
          if (await _watchRewardedAd(context, preserveBanner: preserveBanner)) {
            return true;
          }
          if (!context.mounted) return false;
          if (!await _requireInternet(context, preserveBanner) ||
              !context.mounted) {
            return false;
          }
          unavailable = true;
          continue;
        }
        final outcome = await wallet.spendCoins(
          gameId: gameId,
          reason: reason,
        );
        if (outcome.succeeded) return true;
        if (!context.mounted) return false;

        if (outcome.status == CoinSpendStatus.offline) {
          await showGameplayDialog<void>(
            context: context,
            preserveBanner: preserveBanner,
            builder: (dialog) => AlertDialog(
              title: const Text('Internet connection needed'),
              content: Text(
                outcome.message ?? 'Connect to the internet to spend coins.',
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

        if (outcome.status == CoinSpendStatus.pendingDeletion ||
            outcome.status == CoinSpendStatus.error) {
          await showGameplayDialog<void>(
            context: context,
            preserveBanner: preserveBanner,
            builder: (dialog) => AlertDialog(
              title: Text(
                outcome.status == CoinSpendStatus.pendingDeletion
                    ? 'Account deletion pending'
                    : 'Could not spend coins',
              ),
              content: Text(
                outcome.message ?? 'Please try again when ready.',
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

  static Future<bool> _watchRewardedAd(
    BuildContext context, {
    required bool preserveBanner,
  }) async {
    final ads = AdService.instance;
    if (ads.canAttemptRewardedLoad && context.mounted) {
      final navigator = Navigator.of(context);
      final route = DialogRoute<void>(
        context: context,
        barrierColor: preserveBanner ? Colors.transparent : null,
        barrierDismissible: false,
        builder: (dialogContext) {
          const card = PopScope(
            canPop: false,
            child: AlertDialog(
              content: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(width: 16),
                  Flexible(child: Text('Loading ad...')),
                ],
              ),
            ),
          );
          if (!preserveBanner) return card;
          return buildGameplayDialogBackdrop(
            dialogContext: dialogContext,
            barrierDismissible: false,
            child: card,
          );
        },
      );
      unawaited(navigator.push(route));
      try {
        await ads.preloadRewardedAd();
      } finally {
        if (navigator.mounted && route.isActive) {
          navigator.removeRoute(route);
        }
      }
      if (!context.mounted) return false;
    }
    return ads.showRewardedAd();
  }

  static bool _rewardOpen = false;

  static Future<bool> _requireInternet(
    BuildContext context,
    bool preserveBanner,
  ) async {
    final online = await ConnectivityHelper.hasInternet();
    if (!context.mounted) return false;
    if (online) return true;
    await showGameplayDialog<void>(
      context: context,
      preserveBanner: preserveBanner,
      builder: (dialog) => AlertDialog(
        title: const Text('Internet connection needed'),
        content: const Text(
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
    this.adStyle,
    this.gameId = 'unknown',
    this.reason = 'continue_round',
  });
  final VoidCallback onReward;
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

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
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
  }
}
