import 'package:flutter/material.dart';

class StoreTermsScreen extends StatelessWidget {
  const StoreTermsScreen({super.key});

  static const _terms = [
    (
      'Ad-Free Pass coverage',
      'An active Ad-Free Pass removes standard ads in the games available when you buy it, as well as standard GameNest app ads such as banners.',
    ),
    (
      'Optional rewarded ads',
      'Rewarded ads are separate from all Ad-Free Passes, including Monthly, Yearly and Lifetime. When a game offers a reward such as a hint or an extra turn, you can choose to watch an ad to receive it. A pass does not unlock the reward automatically. You can decline any offer.',
    ),
    (
      'Future games and features',
      'GameNest may include new games in active passes at its discretion. Many future games may be included. Some may have their own ads, premium features or purchase requirements. Inclusion can vary by game. If a new game is excluded, your pass still covers the games available when you bought it and the standard app ads described above.',
    ),
    (
      'Changes to GameNest',
      'GameNest may add, replace or retire games, features and ad formats as the app evolves. We will communicate material changes to paid benefits where reasonably practicable. Any changes are subject to applicable law and Google Play policies. These terms do not limit your statutory rights.',
    ),
    (
      'Billing and renewal',
      'The Monthly Pass covers one billing month and the Yearly Pass covers one billing year. Both renew automatically unless you cancel before the next renewal in Google Play under Payments & subscriptions. Access continues through the active paid period and any Google Play billing grace period, and ends if the subscription expires, enters account hold, is paused, or is refunded or revoked. Google Play shows the final price before you confirm.',
    ),
    (
      'Changing passes',
      'While a pass is active, GameNest blocks new pass purchases. To change plans, manage your renewal in Google Play and choose another pass after your existing coverage ends. If you already have multiple passes, check each subscription in Google Play. Buying a Lifetime Pass does not cancel an existing subscription.',
    ),
    (
      'Lifetime Pass',
      'The Lifetime Pass is a one-time purchase that lasts for as long as the GameNest service operates, subject to the coverage above. “Lifetime” refers to the GameNest service. The app and individual games may be retired.',
    ),
    (
      'Virtual coins',
      'Coins are digital items for use within GameNest. They have no cash value and cannot be redeemed for money, transferred to another user or resold.',
    ),
    (
      'Refunds and billing issues',
      'Completed purchases are generally non-refundable. Exceptions apply where Google Play approves a refund or applicable law requires one. If you see a duplicate charge or paid content is missing, check your Google Play order history and contact Google Play support or the developer through the app listing.',
    ),
    (
      'Account security',
      'Keep your Google Play account and purchase credentials secure. Use Google Play purchase verification on shared devices. If you spot a charge you did not authorize, report it to Google Play.',
    ),
    (
      'Misuse and reversed purchases',
      'GameNest may investigate payment abuse or coin manipulation. Access or coins tied to a refunded, reversed or fraudulent purchase may be withdrawn, subject to applicable law and Google Play policies.',
    ),
    (
      'Accepting the terms',
      'Review these terms and the price and purchase details shown by Google Play before confirming an order. Completing the purchase indicates acceptance of the applicable purchase terms.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Terms & Conditions')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(22),
              children: [
                Text('GameNest Store', style: theme.textTheme.headlineSmall),
                for (final (heading, body) in _terms) ...[
                  const SizedBox(height: 20),
                  Semantics(
                    header: true,
                    child: Text(heading, style: theme.textTheme.titleMedium),
                  ),
                  const SizedBox(height: 6),
                  Text(body, style: theme.textTheme.bodyLarge),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
