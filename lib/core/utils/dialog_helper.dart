import 'package:flutter/material.dart';
import '../../services/coin_wallet.dart';
import '../../screens/store_screen.dart';

/// Helper class for common dialog operations
class DialogHelper {
  static Future<bool> showRestartConfirmation(
    BuildContext context, {
    String title = 'Restart game?',
    String message = 'Start the current round over?',
    String confirmLabel = 'Restart',
  }) async {
    final confirmed = await showDialog<bool>(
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
    String? initialChoice, String title = 'Get a hint',
    String message = 'Watch an ad to unlock a hint.',
  }) async {
    if (_rewardOpen) return false;
    _rewardOpen = true;
    try {
      final wallet = CoinWallet.instance;
      await wallet.load();
      var unavailable = false;
      while (context.mounted) {
        final choice = initialChoice ?? await showDialog<String>(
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
        if (choice == 'ad') {
          // No ad provider is configured yet.
          unavailable = true;
          continue;
        }
        if (await wallet.spendRewardCoins()) return true;
        if (context.mounted)
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const StoreScreen(openAtCoins: true),
            ),
          );
        return false;
      }
      return false;
    } finally {
      _rewardOpen = false;
    }
  }

  static bool _rewardOpen = false;
  /// Show exit game confirmation dialog
  /// Returns true if user confirms exit, false otherwise
  static Future<bool> showExitConfirmation(
    BuildContext context, {
    String message =
        'Are you sure you want to exit? Your progress will be lost.',
  }) async {
    final result = await showDialog<bool>(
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

class RewardCoinLabel extends StatelessWidget {
  const RewardCoinLabel({super.key});
  @override
  Widget build(BuildContext context) =>ValueListenableBuilder<int>(
                  valueListenable: CoinWallet.instance.balance,
                  builder: (_, balance, child) => Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Spend 5 coins ('),
                      const Icon(
                        Icons.monetization_on,
                        size: 16,
                        color: Colors.amber,
                      ),
                      Text(' $balance)'),
                    ],
                  ),
                );
}

class ContinueRewardButtons extends StatelessWidget {
  const ContinueRewardButtons({super.key, required this.onReward});
  final VoidCallback onReward;
  @override
  Widget build(BuildContext context) {
    Future<void> choose(String choice) async {
      if (await DialogHelper.showRewardPrompt(context, initialChoice: choice) && context.mounted) onReward();
    }
    return Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 6, children: [
      FilledButton.tonalIcon(onPressed: () => choose('ad'), icon: const Icon(Icons.ondemand_video), label: const Text('Watch ad to continue')),
      OutlinedButton(onPressed: () => choose('coins'), child: const RewardCoinLabel()),
    ]);
  }
}