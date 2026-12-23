import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/account_service.dart';
import '../services/billing_service.dart';
import '../services/coin_wallet.dart';
import '../widgets/auth_dialog.dart';
import 'store_terms_screen.dart';

class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key, this.openAtCoins = false});
  final bool openAtCoins;

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  bool _waitingForAccount = false;

  @override
  void initState() {
    super.initState();
    // The home update prompt also listens to billing. Notify it only after
    // the navigator has finished building this route.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final billing = BillingService.instance;
      billing.clearFeedback();
      if (billing.canQueryProducts) unawaited(billing.loadProducts());
    });
  }

  void _openTerms(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const StoreTermsScreen()));
  }

  Future<void> _manageSubscriptions() async {
    try {
      if (await launchUrl(
        Uri.https('play.google.com', '/store/account/subscriptions'),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Some devices have no application registered for Play links.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Open Google Play, then Payments & subscriptions → Subscriptions.'),
      ),
    );
  }

  Future<void> _onOfferTap(
    BuildContext context, {
    required StoreOffer offer,
    required BillingState billing,
    required AccountSnapshot account,
  }) async {
    final displayPrice = billing.priceForOffer(offer);
    if (!account.isSignedIn) {
      final createNow = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Account required to purchase'),
          content: Text(
            'Create or sign in to a GameNest account before purchasing ${offer.title} ($displayPrice) so your Ad-Free Passes, Virtual Coins, and covered games are saved to your 10-digit Account ID and restored after reinstall.',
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
      if (createNow != true || !context.mounted) return;

      final signedIn = await showAuthDialog(
        context,
        title: 'Save your purchases',
        message:
            'Use your GameNest account to keep your coins and passes across devices.',
        initialSignUp: true,
      );
      if (!signedIn || !context.mounted) return;
      await _launchPurchaseFlow(context, offer: offer, displayPrice: displayPrice);
      return;
    }

    await _launchPurchaseFlow(context, offer: offer, displayPrice: displayPrice);
  }

  Future<void> _launchPurchaseFlow(
    BuildContext context, {
    required StoreOffer offer,
    required String displayPrice,
  }) async {
    final account = AccountService.instance.state.value;
    final accounts = AccountService.instance;
    if (accounts.accountDetailsPending) {
      if (_waitingForAccount) return;
      _waitingForAccount = true;
      final bool ready;
      try {
        ready = await accounts.loadAccountDetails();
      } finally {
        _waitingForAccount = false;
      }
      if (!context.mounted || accounts.state.value.signedInUid != account.signedInUid) return;
      if (!ready) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t load your account. Tap the offer to retry.')),
        );
        return;
      }
    }
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) return;
    final accountCode = accounts.state.value.accountCode;
    final idLabel = accountCode.isNotEmpty
        ? 'Account ID $accountCode'
        : 'your GameNest account';

    final result = await BillingService.instance.purchaseOffer(
      offer,
      canLaunch: () => context.mounted && ModalRoute.of(context)?.isCurrent == true,
    );
    if (!context.mounted) return;

    if (result == BillingLaunchResult.passAlreadyOwned) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You already have an active or pending pass. Check your purchases in Google Play.')),
      );
      return;
    }
    if (result == BillingLaunchResult.storeUnavailable ||
        result == BillingLaunchResult.productUnavailable) {
      final reason = result == BillingLaunchResult.storeUnavailable
          ? 'Google Play Billing is unavailable on this device or build right now.'
          : '${offer.title} ($displayPrice, ID: ${offer.productId}) is waiting to be published in Google Play Console before checkout can start for $idLabel.';
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Checkout unavailable'),
          content: Text(reason),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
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
            child: ListenableBuilder(
              listenable: Listenable.merge([
                AccountService.instance.state,
                BillingService.instance.state,
              ]),
              builder: (context, _) {
                final account = AccountService.instance.state.value;
                final billing = BillingService.instance.state.value;
                final grants = account.effectivePass.currentGrants().toList();
                final hasSubscription = grants.any((pass) => pass.passType != 'lifetime');
                return SingleChildScrollView(
                  reverse: widget.openAtCoins,
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (billing.isBusy)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: LinearProgressIndicator(),
                        ),
                      if (!billing.hasAnyLiveProduct)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            'Checkout is currently unavailable.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (billing.errorMessage case final error?)
                        _FeedbackBanner(
                          message: error,
                          isError: true,
                          onDismiss: BillingService.instance.clearFeedback,
                        )
                      else if (billing.noticeMessage case final notice?)
                        _FeedbackBanner(
                          message: notice,
                          isError: false,
                          onDismiss: BillingService.instance.clearFeedback,
                        ),
                      _StoreAccountBanner(
                        account: account,
                        billing: billing,
                        onSignInTap: () => showAuthDialog(
                          context,
                          message:
                              'Link your Ad-Free Passes and Virtual Coins to your unique 10-digit Account ID.',
                          initialSignUp: true,
                        ),
                      ),
                      if (billing.pendingProductIds.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            'Waiting for Google Play payment confirmation for ${billing.pendingProductIds.map((id) => StoreOfferCatalog.byId(id)?.title ?? id).join(', ')}. Use Restore Purchases to check again.',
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
                      if (hasSubscription) ...[
                        Text(
                          grants.length > 1
                              ? 'You have overlapping passes. Check Google Play for subscriptions that may still renew.'
                              : 'To switch passes, cancel renewal in Google Play and wait for your current pass to end.',
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _manageSubscriptions,
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('Manage subscriptions'),
                          ),
                        ),
                      ],
                      for (final offer in StoreOfferCatalog.passes)
                        _OfferCard(
                          icon: switch (offer.productId) {
                            'ad_free_monthly' => Icons.calendar_view_month,
                            'ad_free_yearly' => Icons.event_available_outlined,
                            _ => Icons.all_inclusive,
                          },
                          name: offer.title,
                          subtitle: grants.any((grant) => grant.productId == offer.productId)
                              ? 'Active on this account'
                              : grants.isNotEmpty
                              ? 'Already covered by your pass'
                              : offer.subtitle,
                          price: billing.priceForOffer(offer),
                          busy: billing.purchasePending &&
                              billing.activeProductId == offer.productId,
                          onTap: billing.blocksOffer(offer, account)
                              ? null
                              : () => _onOfferTap(
                                    context,
                                    offer: offer,
                                    billing: billing,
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
                      for (final offer in StoreOfferCatalog.coins)
                        _OfferCard(
                          icon: Icons.toll_outlined,
                          name: offer.title,
                          price: billing.priceForOffer(offer),
                          isCoin: true,
                          busy: billing.purchasePending &&
                              billing.activeProductId == offer.productId,
                          onTap: billing.blocksOffer(offer, account)
                              ? null
                              : () => _onOfferTap(
                                    context,
                                    offer: offer,
                                    billing: billing,
                                    account: account,
                                  ),
                        ),
                      const SizedBox(height: 12),
                      Center(
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (account.isSignedIn)
                              TextButton.icon(
                                onPressed: billing.isBusy
                                    ? null
                                    : () => BillingService.instance
                                        .restorePurchases(),
                                icon: const Icon(Icons.restore),
                                label: const Text('Restore Purchases'),
                              ),
                            TextButton.icon(
                              onPressed: () => _openTerms(context),
                              icon: const Icon(Icons.description_outlined),
                              label: const Text('Terms & Conditions'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = isError ? colors.errorContainer : colors.primaryContainer;
    final fg = isError ? colors.onErrorContainer : colors.onPrimaryContainer;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(
                isError ? Icons.error_outline : Icons.check_circle_outline,
                color: fg,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(color: fg),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onDismiss,
                icon: Icon(Icons.close, size: 18, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StoreAccountBanner extends StatelessWidget {
  const _StoreAccountBanner({
    required this.account,
    required this.billing,
    required this.onSignInTap,
  });

  final AccountSnapshot account;
  final BillingState billing;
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
      color: colors.primaryContainer,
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
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  account.effectivePass.isActiveNow()
                      ? 'Ad-Free Pass active'
                      : billing.hasAnyLiveProduct
                      ? 'Google Play Billing ready'
                      : (account.email ?? 'Ready to sync purchases'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ],
            ),
            TextButton.icon(
              onPressed: account.busy || billing.isBusy
                  ? null
                  : () async {
                      await AccountService.instance.refreshAccount();
                      await BillingService.instance.loadProducts(force: true);
                    },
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
    this.busy = false,
  });

  final IconData icon;
  final String name;
  final String price;
  final VoidCallback? onTap;
  final String? subtitle;
  final bool isCoin;
  final bool busy;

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
              if (busy)
                const Padding(
                  padding: EdgeInsets.only(left: 8, top: 4),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
