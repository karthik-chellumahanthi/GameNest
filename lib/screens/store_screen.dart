import 'package:flutter/material.dart';

import 'store_terms_screen.dart';
import '../services/coin_wallet.dart';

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
            child: SingleChildScrollView(reverse: openAtCoins,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Checkout is currently unavailable.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                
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
                          'Removes standard ads in games available when you buy and app-wide ads such as banners. Future games may also be included. Optional rewarded ads are separate from every pass.',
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
                    ),
                  const SizedBox(height: 24),
                Text('Virtual Coins', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 6),
                ValueListenableBuilder<int>(
                  valueListenable: CoinWallet.instance.balance,
                  builder: (_, coins, child) =>
                      Text('Wallet balance: $coins coins'),
                ),
                const SizedBox(height: 12),
                for (final (name, price) in _coins)
                  _OfferCard(
                    icon: Icons.toll_outlined,
                    name: name,
                    price: price,
                    isCoin: true,
                  ),
                const SizedBox(height: 12),
                Center(
                  child: TextButton.icon(
                    onPressed: () => _openTerms(context),
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('Terms & Conditions'),
                  ),
                ),
              ]),
            ),
          ),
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
    this.subtitle,
    this.isCoin = false,
  });

  final IconData icon;
  final String name;
  final String price;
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
    );
  }
}
