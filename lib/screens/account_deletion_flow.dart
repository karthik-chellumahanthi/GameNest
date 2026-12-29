import 'package:flutter/material.dart';

import '../services/account_service.dart';

/// Launches the 3-screen serious account deletion flow. Returns true if the
/// account was permanently deleted.
Future<bool> launchAccountDeletionFlow(BuildContext context) async {
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) => const DeletionConfirmStepScreen(),
    ),
  );
  return result == true;
}

/// Step 1 of 3: Initial confirmation screen warning what account deletion affects.
class DeletionConfirmStepScreen extends StatelessWidget {
  const DeletionConfirmStepScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final snapshot = AccountService.instance.state.value;

    return Scaffold(
      appBar: AppBar(title: const Text('Delete Account (1 of 3)')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 52,
                  color: colors.error,
                ),
                const SizedBox(height: 12),
                Text(
                  'Are you sure you want to delete your GameNest account?',
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (snapshot.accountCode.isNotEmpty)
                          Text(
                            'Account ID: ${snapshot.accountCode}',
                            style: theme.textTheme.titleMedium,
                          ),
                        if (snapshot.email case final email?) ...[
                          const SizedBox(height: 4),
                          Text(email, style: theme.textTheme.bodyMedium),
                        ],
                        const Divider(height: 24),
                        const Text('Deleting your account affects:'),
                        const SizedBox(height: 8),
                        const _BulletLine('Your unique 10-digit GameNest ID'),
                        const _BulletLine('All Ad-Free Passes and purchase history'),
                        const _BulletLine(
                          'All remaining Virtual Coins and transaction records',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                  ),
                  onPressed: () async {
                    final completed = await Navigator.of(context).push<bool>(
                      MaterialPageRoute<bool>(
                        builder: (_) => const DeletionTypeWordStepScreen(),
                      ),
                    );
                    if (completed == true && context.mounted) {
                      Navigator.of(context).pop(true);
                    }
                  },
                  child: const Text('Continue to Delete'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel and Keep Account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Step 2 of 3: Requires the user to type the word `delete` before continuing.
class DeletionTypeWordStepScreen extends StatefulWidget {
  const DeletionTypeWordStepScreen({super.key});

  @override
  State<DeletionTypeWordStepScreen> createState() =>
      _DeletionTypeWordStepScreenState();
}

class _DeletionTypeWordStepScreenState
    extends State<DeletionTypeWordStepScreen> {
  final _controller = TextEditingController();
  String? _validationError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onConfirmWord() async {
    final entered = _controller.text.trim().toLowerCase();
    if (entered != 'delete') {
      setState(
        () => _validationError = 'Type the word "delete" exactly to continue.',
      );
      return;
    }
    setState(() => _validationError = null);

    final completed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const DeletionPermanentNoticeStepScreen(),
      ),
    );
    if (completed == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Verify Deletion (2 of 3)')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Type "delete" to proceed',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  'This confirms you intentionally want to request permanent removal of your GameNest account.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _controller,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _onConfirmWord(),
                  decoration: InputDecoration(
                    labelText: 'Type delete',
                    hintText: 'delete',
                    border: const OutlineInputBorder(),
                    errorText: _validationError,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                  ),
                  onPressed: _onConfirmWord,
                  child: const Text('Confirm and Continue'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Go Back'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Step 3 of 3: Final permanent-loss acknowledgement + Google Play subscription
/// reminder before immediate permanent deletion.
class DeletionPermanentNoticeStepScreen extends StatefulWidget {
  const DeletionPermanentNoticeStepScreen({super.key});

  @override
  State<DeletionPermanentNoticeStepScreen> createState() =>
      _DeletionPermanentNoticeStepScreenState();
}

class _DeletionPermanentNoticeStepScreenState
    extends State<DeletionPermanentNoticeStepScreen> {
  bool _submitting = false;
  String? _error;

  Future<void> _submitDeletionRequest() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await AccountService.instance.requestAccountDeletion();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = AccountService.friendlyErrorMessage(err);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Final Notice (3 of 3)')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Permanent Action Warning',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: colors.onErrorContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Deleting your account immediately and permanently removes all Ad-Free Passes, Google Play purchases synced to this account, Virtual Coins, and your 10-digit Account ID. This action cannot be undone or recovered.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'What happens to your records',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Your profile, wallet and in-app purchase history are deleted. Limited purchase identifiers and payment status records remain to prevent duplicate claims and handle refunds. Google Play keeps its own order history. Game progress saved on this device is separate from your account.',
                        ),
                        const Divider(height: 24),
                        Text(
                          'Active Google Play Subscriptions',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Deleting your GameNest account does not automatically cancel an active recurring Google Play subscription. Open Google Play Store -> Payments & subscriptions -> Subscriptions to avoid future charges.',
                        ),
                      ],
                    ),
                  ),
                ),
                if (_error case final err?) ...[
                  const SizedBox(height: 12),
                  Text(
                    err,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.error,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                  ),
                  onPressed: _submitting ? null : _submitDeletionRequest,
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Delete Account Permanently'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed:
                      _submitting ? null : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BulletLine extends StatelessWidget {
  const _BulletLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• '),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

