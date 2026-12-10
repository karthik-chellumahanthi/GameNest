import 'package:flutter/material.dart';

import '../services/account_service.dart';
import '../services/coin_wallet.dart';
import '../widgets/auth_dialog.dart';
import 'store_terms_screen.dart';

class StoreScreen extends StatelessWidget {
  const StoreScreen({super.key, this.openAtCoins = false});
  final bool openAtCoins;

  static const _passes = [
    (
      Icons.calendar_view_month,
      'Monthly Pass',
      'Renews monthly unless canceled',
      '₹15 / month',
    ),
    (
      Icons.event_available_outlined,
      'Yearly Pass',
      'Renews yearly unless canceled',
      '₹120 / year',
    ),
    (
      Icons.all_inclusive,
      'Lifetime Pass',
      'One payment for the life of GameNest',
      '₹230',
    ),
  ];
  static const _coins = [
    ('100 coins', '₹12'),
    ('230 coins', '₹25'),
    ('450 coins', '₹40'),
  ];

  void _openTerms(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const StoreTermsScreen()));
  }

  Future<void> _onOfferTap(
    BuildContext context, {
    required String name,
    required String price,
    required AccountSnapshot account,
  }) async {
    if (!account.isSignedIn) {
      final createNow = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Account required to purchase'),
          content: Text(
            'Create or sign in to a GameNest account before purchasing $name ($price) so your Ad-Free Passes, Virtual Coins, and covered games are saved to your 10-digit Account ID and restored after reinstall.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Create Account / Sign In'),
            ),
          ],
        ),
      );
      if (createNow == true && context.mounted) {
        await showAuthDialog(
          context,
          title: 'Save Purchases to Your Account',
          message:
              'Create a free account or sign in to store your purchases, coins balance, and pass coverage in Firestore.',
          initialSignUp: true,
        );
      }
      return;
    }

    if (account.isPendingDeletion) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Account deletion pending'),
          content: const Text(
            'Your account is in the 48-hour deletion cooldown. Recover your account in Profile before purchasing passes or coins.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final idLabel = account.accountCode.isNotEmpty
        ? 'Account ID ${account.accountCode}'
        : 'your GameNest account';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Checkout unavailable'),
        content: Text(
          '$name ($price) is ready for $idLabel once Google Play Billing products and server receipt credentials are enabled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('GameNest Store'),
        actions: [
          IconButton(
            tooltip: 'Terms & Conditions',
            onPressed: () => _openTerms(context),
            icon: const Icon(Icons.description_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ValueListenableBuilder<AccountSnapshot>(
              valueListenable: AccountService.instance.state,
              builder: (context, account, _) => SingleChildScrollView(
                reverse: openAtCoins,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Checkout is currently unavailable.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    _StoreAccountBanner(
                      account: account,
                      onSignInTap: () => showAuthDialog(
                        context,
                        title: 'Sign In or Create Account',
                        message:
                            'Link your Ad-Free Passes and Virtual Coins to your unique 10-digit Account ID.',
                        initialSignUp: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xff452889), Color(0xff693ba5)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ad-Free Passes',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Removes standard ads in games available when you buy and app-wide ads such as banners. Future games are also included by default unless excluded later. Optional rewarded ads are separate from every pass.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final (icon, name, subtitle, price) in _passes)
                      _OfferCard(
                        icon: icon,
                        name: name,
                        subtitle: subtitle,
                        price: price,
                        onTap: () => _onOfferTap(
                          context,
                          name: name,
                          price: price,
                          account: account,
                        ),
                      ),
                    const SizedBox(height: 24),
                    Text('Virtual Coins', style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 6),
                    ValueListenableBuilder<int>(
                      valueListenable: CoinWallet.instance.balance,
                      builder: (_, coins, _) =>
                          Text('Wallet balance: $coins coins'),
                    ),
                    const SizedBox(height: 12),
                    for (final (name, price) in _coins)
                      _OfferCard(
                        icon: Icons.toll_outlined,
                        name: name,
                        price: price,
                        isCoin: true,
                        onTap: () => _onOfferTap(
                          context,
                          name: name,
                          price: price,
                          account: account,
                        ),
                      ),
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => _openTerms(context),
                        icon: const Icon(Icons.description_outlined),
                        label: const Text('Terms & Conditions'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreAccountBanner extends StatelessWidget {
  const _StoreAccountBanner({
    required this.account,
    required this.onSignInTap,
  });

  final AccountSnapshot account;
  final VoidCallback onSignInTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (!account.isSignedIn) {
      return Card(
        elevation: 0,
        color: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Playing as guest. Create an account when purchasing to save passes and coins.',
              ),
              FilledButton.tonal(
                onPressed: onSignInTap,
                child: const Text('Sign In / Create Account'),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      elevation: 0,
      color: account.isPendingDeletion
          ? colors.errorContainer
          : colors.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Wrap(
          spacing: 10,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.accountCode.isNotEmpty
                      ? 'Account ID: ${account.accountCode}'
                      : 'Signed in',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: account.isPendingDeletion
                        ? colors.onErrorContainer
                        : colors.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  account.isPendingDeletion
                      ? 'Deletion cooldown active — recover account in Profile.'
                      : account.effectivePass.isActiveNow()
                          ? 'Ad-Free Pass active'
                          : (account.email ?? 'Ready to sync purchases'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: account.isPendingDeletion
                        ? colors.onErrorContainer
                        : colors.onPrimaryContainer,
                  ),
                ),
              ],
            ),
            TextButton.icon(
              onPressed: account.busy
                  ? null
                  : () => AccountService.instance.refreshAccount(),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.icon,
    required this.name,
    required this.price,
    required this.onTap,
    this.subtitle,
    this.isCoin = false,
  });

  final IconData icon;
  final String name;
  final String price;
  final VoidCallback onTap;
  final String? subtitle;
  final bool isCoin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final priceLabel = Text(
      price,
      style: theme.textTheme.titleMedium?.copyWith(
        color: colors.primary,
        fontWeight: FontWeight.w700,
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(18),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: isCoin
                      ? const Color(0xffffedc8)
                      : colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Icon(
                    icon,
                    color: isCoin
                        ? const Color(0xff795318)
                        : colors.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: theme.textTheme.titleMedium),
                        if (subtitle case final description?)
                          Text(description, style: theme.textTheme.bodySmall),
                        if (!isCoin) ...[const SizedBox(height: 5), priceLabel],
                      ],
                    ),
                    if (isCoin) priceLabel,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
