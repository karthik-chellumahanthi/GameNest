import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/account_service.dart';
import '../services/billing_service.dart';
import '../widgets/auth_dialog.dart';
import 'account_deletion_flow.dart';
import 'privacy_policy_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String? _requestedHistoryUid;

  @override
  void initState() {
    super.initState();
    AccountService.instance.state.addListener(_onAccountChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeLoadHistory();
    });
  }

  @override
  void dispose() {
    AccountService.instance.state.removeListener(_onAccountChanged);
    super.dispose();
  }

  void _onAccountChanged() {
    _maybeLoadHistory();
  }

  void _maybeLoadHistory() {
    final account = AccountService.instance.state.value;
    if (!account.isSignedIn) {
      _requestedHistoryUid = null;
      return;
    }
    if (account.deletionPending || account.profile == null || _requestedHistoryUid == account.signedInUid) return;
    _requestedHistoryUid = account.signedInUid;
    unawaited(AccountService.instance.ensureHistoryLoaded());
  }

  Future<void> _copyAccountCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Account ID $code copied')),
    );
  }

  Future<void> _confirmSignOut() async {
    final account = AccountService.instance.state.value;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
          content: Text(
            account.deletionPending
                ? 'Logging out stops status checks on this device. Any deletion already accepted by GameNest will still finish.'
                : 'You can continue playing all games as a guest, and sign back in anytime to restore your Ad-Free Pass and Virtual Coins.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
    if (confirmed == true && account.signedInUid == AccountService.instance.state.value.signedInUid) {
      await AccountService.instance.signOut();
    }
  }

  Future<void> _startDeleteFlow() async {
    final result = await launchAccountDeletionFlow(context);
    if (result != null) _showDeletionStatus(result);
  }

  Future<void> _checkDeletion() async {
    final result = await AccountService.instance.checkPendingDeletion();
    _showDeletionStatus(result);
  }

  void _showDeletionStatus(AccountDeletionResult? result) {
    if (!mounted) return;
    if (AccountService.instance.state.value.isSignedIn &&
        (result == AccountDeletionResult.deleted ||
            result == AccountDeletionResult.signedOut)) {
      return;
    }
    final message = switch (result) {
      AccountDeletionResult.deleted => 'Your account has been permanently deleted.',
      AccountDeletionResult.pending => 'Deletion is unconfirmed. We’ll check again automatically.',
      AccountDeletionResult.signedOut => 'Your session ended. We couldn’t confirm deletion.',
      null => 'Your account still exists. You can request deletion again.',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: const [PrivacyPolicyButton()],
      ),
      body: SafeArea(
        child: ValueListenableBuilder<AccountSnapshot>(
          valueListenable: AccountService.instance.state,
          builder: (context, account, _) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: account.deletionPending
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.hourglass_top_rounded, size: 40),
                          const SizedBox(height: 16),
                          Text('Checking account deletion',
                              style: Theme.of(context).textTheme.titleLarge,
                              textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          const Text(
                            'We haven’t received confirmation yet. GameNest will check again when you’re online. You can leave this screen.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: _checkDeletion,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Check status'),
                          ),
                          TextButton(onPressed: _confirmSignOut, child: const Text('Log Out')),
                        ],
                      ),
                    )
                  : account.isSignedIn
                  ? _SignedInProfileBody(
                      account: account,
                      onCopyCode: _copyAccountCode,
                      onSignOutTap: _confirmSignOut,
                      onDeleteTap: _startDeleteFlow,
                    )
                  : _GuestProfileBody(
                      onOpenAuth: (initialSignUp) => showAuthDialog(
                        context,
                        message:
                            'Keep your coins, passes, and purchase history when you switch devices.',
                        initialSignUp: initialSignUp,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GuestProfileBody extends StatelessWidget {
  const _GuestProfileBody({required this.onOpenAuth});

  final Future<bool> Function(bool initialSignUp) onOpenAuth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  child: const Icon(Icons.person_outline, size: 32),
                ),
                const SizedBox(height: 12),
                Text('Guest player', style: theme.textTheme.titleLarge),
                const SizedBox(height: 6),
                const Text(
                  'Play all 36 games immediately without signing in. Create or sign in to an account to get your unique 10-digit Account ID and sync passes and Virtual Coins.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => onOpenAuth(true),
                  icon: const Icon(Icons.person_add_outlined),
                  label: const Text('Create Account'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => onOpenAuth(false),
                  icon: const Icon(Icons.login),
                  label: const Text('Sign In / Restore Purchases'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SignedInProfileBody extends StatelessWidget {
  const _SignedInProfileBody({
    required this.account,
    required this.onCopyCode,
    required this.onSignOutTap,
    required this.onDeleteTap,
  });

  final AccountSnapshot account;
  final Future<void> Function(String code) onCopyCode;
  final VoidCallback onSignOutTap;
  final VoidCallback onDeleteTap;

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return 'Lifetime / No expiry';
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  Future<void> _openOrderHistory(BuildContext context) async {
    try {
      final opened = await launchUrl(
        Uri.https('play.google.com', '/store/account/orderhistory'),
        mode: LaunchMode.externalApplication,
      );
      if (opened) return;
    } catch (_) {
      // Some devices have neither the Play Store nor a browser installed.
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'In Google Play, open Payments & subscriptions, then Budget & history.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final profile = account.profile;
    final passes = account.effectivePass.currentGrants().toList();
    final code = account.accountCode;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (profile == null || AccountService.instance.accountSetupFailed)
          ListTile(
            title: Text(account.lastError ?? 'Loading account…'),
            trailing: TextButton(
              onPressed: () => AccountService.instance.loadAccountDetails(),
              child: const Text('Retry'),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  child: const Icon(Icons.verified_user_outlined, size: 30),
                ),
                const SizedBox(height: 10),
                Text(
                  account.displayName?.isNotEmpty == true
                      ? account.displayName!
                      : (account.email ?? 'GameNest Player'),
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                if (account.email case final email?) ...[
                  const SizedBox(height: 4),
                  Text(
                    email,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    Chip(
                      avatar: Icon(
                        profile?.authProvider == 'google'
                            ? Icons.g_mobiledata_rounded
                            : Icons.email_outlined,
                        size: 18,
                      ),
                      label: Text(
                        profile?.authProvider == 'google'
                            ? 'Google Account'
                            : 'Email & Password',
                      ),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.copy_outlined, size: 16),
                      label: Text(
                        code.isNotEmpty
                            ? 'ID: $code'
                            : 'Provisioning Account ID...',
                      ),
                      onPressed: code.isNotEmpty
                          ? () => onCopyCode(code)
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Wallet & Ad-Free Pass', style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.monetization_on, color: Colors.amber),
                  title: Text('${account.coinBalance} Virtual Coins'),
                  subtitle: profile != null
                      ? Text(
                          'Purchased: ${profile.totalCoinsPurchased} • Spent: ${profile.totalCoinsSpent}',
                        )
                      : null,
                ),
                const Divider(height: 8),
                if (passes.isEmpty)
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.block_outlined),
                    title: Text('No Active Ad-Free Pass'),
                    subtitle: Text('Get an Ad-Free Pass in Store to remove gameplay banner ads.'),
                  ),
                for (final pass in passes)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.verified, color: colors.primary),
                    title: Text('Ad-Free Pass Active (${pass.passType ?? 'Pass'})'),
                    subtitle: Text(
                      pass.passType == 'lifetime'
                          ? 'Lifetime access'
                          : '${pass.autoRenewing ? 'Renews' : 'Expires'} on ${_formatDateTime(pass.expiresAt)}',
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _HistorySectionCard(
          title: 'Purchase History',
          loadingText: 'Loading purchase history...',
          emptyText: 'No purchases recorded on this account yet.',
          loading: account.purchasesLoading,
          errorMessage: account.purchasesError,
          hasMore: account.hasMorePurchases,
          loadMoreLabel: 'Load more purchases',
          onRetry: () =>
              AccountService.instance.loadPurchases(forceRefresh: true),
          onLoadMore: () => AccountService.instance.loadMorePurchases(),
          children: [
            for (final purchase in account.purchases)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  StoreOfferCatalog.byId(purchase.productId)?.title ??
                      purchase.productId,
                ),
                subtitle: Text(
                  '${purchase.status}'
                  '${purchase.createdAt != null ? ' • ${_formatDateTime(purchase.createdAt)}' : ''}'
                  '${purchase.expiresAt != null ? ' • Expires: ${_formatDateTime(purchase.expiresAt)}' : ''}',
                ),
              ),
            if (account.purchases.isNotEmpty)
              TextButton.icon(
                onPressed: () => _openOrderHistory(context),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('View amounts paid on Google Play'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _HistorySectionCard(
          title: 'Recent Coin Activity',
          loadingText: 'Loading coin activity...',
          emptyText: 'No coin usage or reward activity yet.',
          loading: account.transactionsLoading,
          errorMessage: account.transactionsError,
          hasMore: account.hasMoreTransactions,
          loadMoreLabel: 'Load more activity',
          onRetry: () =>
              AccountService.instance.loadTransactions(forceRefresh: true),
          onLoadMore: () => AccountService.instance.loadMoreTransactions(),
          children: [
            for (final tx in account.transactions)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${tx.gameId} • ${tx.reason}'),
                subtitle: Text('Balance after: ${tx.balanceAfter}'),
                trailing: Text(
                  tx.amount >= 0 ? '+${tx.amount}' : '${tx.amount}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: tx.amount >= 0 ? Colors.green : colors.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: account.busy
                    ? null
                    : () => AccountService.instance.refreshAccount(
                        includeHistory: true,
                      ),
                icon: const Icon(Icons.refresh),
                label: const Text('Sync Account'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: account.busy ? null : onSignOutTap,
                icon: const Icon(Icons.logout),
                label: const Text('Log Out'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: account.busy
              ? null
              : () async {
                  await BillingService.instance.restorePurchases();
                  await AccountService.instance.ensureHistoryLoaded();
                  if (!context.mounted) return;
                  final billing = BillingService.instance.state.value;
                  final msg = billing.errorMessage ??
                      billing.noticeMessage ??
                      'Purchases synced with Google Play.';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(msg)),
                  );
                },
          icon: const Icon(Icons.restore),
          label: const Text('Restore Play Purchases'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.error,
            side: BorderSide(color: colors.error),
          ),
          onPressed: account.busy ? null : onDeleteTap,
          icon: const Icon(Icons.delete_forever_outlined),
          label: const Text('Delete Account'),
        ),
      ],
    );
  }
}

class _HistorySectionCard extends StatelessWidget {
  const _HistorySectionCard({
    required this.title,
    required this.loadingText,
    required this.emptyText,
    required this.loading,
    required this.errorMessage,
    required this.hasMore,
    required this.loadMoreLabel,
    required this.onRetry,
    required this.onLoadMore,
    required this.children,
  });

  final String title;
  final String loadingText;
  final String emptyText;
  final bool loading;
  final String? errorMessage;
  final bool hasMore;
  final String loadMoreLabel;
  final VoidCallback onRetry;
  final VoidCallback onLoadMore;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (loading && children.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      loadingText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else if (errorMessage != null && children.isEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.error,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              )
            else if (children.isEmpty)
              Text(
                emptyText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else ...[
              ...children,
              if (errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.error,
                    ),
                  ),
                ),
              if (hasMore)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: loading ? null : onLoadMore,
                      icon: loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.expand_more),
                      label: Text(loading ? 'Loading...' : loadMoreLabel),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
