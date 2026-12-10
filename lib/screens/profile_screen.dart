import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/account_models.dart';
import '../services/account_service.dart';
import '../widgets/auth_dialog.dart';
import 'account_deletion_flow.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    AccountService.instance.state.addListener(_onAccountChanged);
    _syncCountdownTimer();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    AccountService.instance.state.removeListener(_onAccountChanged);
    super.dispose();
  }

  void _onAccountChanged() {
    _syncCountdownTimer();
  }

  void _syncCountdownTimer() {
    final pending = AccountService.instance.state.value.isPendingDeletion;
    if (pending && _countdownTimer == null) {
      _countdownTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) {
          if (mounted) setState(() {});
        },
      );
    } else if (!pending && _countdownTimer != null) {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
  }

  Future<void> _copyAccountCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Account ID $code copied')),
    );
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'You can continue playing all games as a guest, and sign back in anytime to restore your Ad-Free Pass and Virtual Coins.',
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
    if (confirmed == true) {
      await AccountService.instance.signOut();
    }
  }

  Future<void> _confirmRecovery() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Recover account?'),
        content: const Text(
          'This will stop the account deletion process and keep your 10-digit Account ID, Ad-Free Passes, purchases, and Virtual Coins.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep Deleting'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirm Recovery'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AccountService.instance.recoverAccount();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Account recovered. Deletion process canceled.'),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AccountService.friendlyErrorMessage(err))),
      );
    }
  }

  Future<void> _startDeleteFlow() async {
    await launchAccountDeletionFlow(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SafeArea(
        child: ValueListenableBuilder<AccountSnapshot>(
          valueListenable: AccountService.instance.state,
          builder: (context, account, _) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: account.isSignedIn
                  ? _SignedInProfileBody(
                      account: account,
                      onCopyCode: _copyAccountCode,
                      onRecoverTap: _confirmRecovery,
                      onSignOutTap: _confirmSignOut,
                      onDeleteTap: _startDeleteFlow,
                    )
                  : _GuestProfileBody(
                      onOpenAuth: (initialSignUp) => showAuthDialog(
                        context,
                        title: initialSignUp ? 'Create Account' : 'Sign In',
                        message:
                            'Save your Virtual Coins, Ad-Free Passes, and purchase history across reinstalls and devices.',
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
    required this.onRecoverTap,
    required this.onSignOutTap,
    required this.onDeleteTap,
  });

  final AccountSnapshot account;
  final Future<void> Function(String code) onCopyCode;
  final VoidCallback onRecoverTap;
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

  String _formatCooldown(Duration duration) {
    final totalSeconds = duration.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}h '
        '${minutes.toString().padLeft(2, '0')}m '
        '${seconds.toString().padLeft(2, '0')}s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final profile = account.profile;
    final pass = account.effectivePass;
    final passActive = pass.isActiveNow();
    final deletion = profile?.deletion ?? AccountDeletionState.none;
    final code = account.accountCode;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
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
        if (deletion.isPending) ...[
          const SizedBox(height: 12),
          Card(
            color: colors.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.hourglass_top_rounded, color: colors.error),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Account Deletion Cooldown Active',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colors.onErrorContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Time left to recover: ${_formatCooldown(deletion.remainingCooldown())}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.onErrorContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (deletion.scheduledPurgeAt case final purgeAt?) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Scheduled permanent deletion: ${_formatDateTime(purgeAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'All Ad-Free Passes, purchases, and Virtual Coins will be lost permanently once deleted. Manage recurring Google Play subscriptions in Google Play -> Payments & subscriptions.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: account.busy ? null : onRecoverTap,
                    icon: const Icon(Icons.restore_rounded),
                    label: const Text('Recover Account'),
                  ),
                ],
              ),
            ),
          ),
        ],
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
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    passActive ? Icons.verified : Icons.block_outlined,
                    color: passActive ? colors.primary : colors.onSurfaceVariant,
                  ),
                  title: Text(
                    passActive
                        ? 'Ad-Free Pass Active (${pass.passType ?? 'Pass'})'
                        : 'No Active Ad-Free Pass',
                  ),
                  subtitle: Text(
                    passActive
                        ? 'Expires: ${_formatDateTime(pass.expiresAt)} • '
                              '${pass.coveredGameIds.length} covered games'
                              '${pass.includeFutureGames ? ' + future games' : ''}'
                        : 'Get an Ad-Free Pass in Store to remove gameplay banner ads.',
                  ),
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
                Text('Purchase History', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (account.purchases.isEmpty)
                  Text(
                    'No purchases recorded on this account yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  )
                else
                  for (final purchase in account.purchases.take(10))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(purchase.productId),
                      subtitle: Text(
                        'Status: ${purchase.status}'
                        '${purchase.expiresAt != null ? ' • Expires: ${_formatDateTime(purchase.expiresAt)}' : ''}',
                      ),
                      trailing: purchase.priceInr != null
                          ? Text('₹${purchase.priceInr}')
                          : null,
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
                Text('Recent Coin Activity', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (account.transactions.isEmpty)
                  Text(
                    'No coin usage or reward activity yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  )
                else
                  for (final tx in account.transactions.take(12))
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
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: account.busy
                    ? null
                    : () => AccountService.instance.refreshAccount(),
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
        if (!deletion.isPending) ...[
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
      ],
    );
  }
}
