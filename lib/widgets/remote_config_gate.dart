import 'package:flutter/material.dart';

import '../services/billing_service.dart';
import '../services/remote_config_service.dart';
import 'update_popup.dart';

/// Enforce blocking notices above the navigator without replacing its routes.
class RemoteConfigGate extends StatefulWidget {
  const RemoteConfigGate({super.key, required this.child});

  final Widget child;

  @override
  State<RemoteConfigGate> createState() => _RemoteConfigGateState();
}

class _RemoteConfigGateState extends State<RemoteConfigGate> {
  bool _retrying = false;

  Future<void> _retryFetch() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await RemoteConfigService.instance.refresh();
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RemoteConfigSnapshot>(
      valueListenable: RemoteConfigService.instance.state,
      child: widget.child,
      builder: (context, config, navigator) => Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: config.blocksAccess,
            child: ExcludeFocus(
              excluding: config.blocksAccess,
              child: TickerMode(
                enabled: !config.blocksAccess,
                child: navigator!,
              ),
            ),
          ),
          if (config.blocksAccess)
            ValueListenableBuilder<BillingState>(
              valueListenable: BillingService.instance.state,
              builder: (context, billing, _) {
                // Google Play owns the payment UI. Keep verification running
                // and give the player the payment result before asking to update.
                if (billing.purchasePending) {
                  return const _BlockingNoticeScreen(
                    icon: Icons.hourglass_top,
                    title: 'Payment in progress',
                    message:
                        'Google Play is processing your purchase. You can finish the payment in Google Play. Your account will update after verification.',
                  );
                }
                final status = billing.errorMessage ?? billing.noticeMessage;
                if (config.maintenanceMode) {
                  return _BlockingNoticeScreen(
                    icon: Icons.engineering_rounded,
                    title: 'Under Maintenance',
                    message: config.maintenanceMessage,
                    paymentStatus: status,
                    primaryLabel: _retrying ? 'Checking...' : 'Retry',
                    onPrimaryTap: _retrying ? null : _retryFetch,
                  );
                }
                return UpdatePopup(
                  config: config,
                  paymentStatus: status,
                  onCheckAgain: _retrying ? null : _retryFetch,
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Optional prompts live on the home route. A live configuration change
/// during play or checkout waits until the player returns home.
class OptionalUpdatePrompt extends StatefulWidget {
  const OptionalUpdatePrompt({super.key, required this.child});

  final Widget child;

  @override
  State<OptionalUpdatePrompt> createState() => _OptionalUpdatePromptState();
}

class _OptionalUpdatePromptState extends State<OptionalUpdatePrompt> {
  String? _dismissedVersion;

  @override
  Widget build(BuildContext context) {
    final onHome = ModalRoute.isCurrentOf(context) == true;
    return ListenableBuilder(
      listenable: Listenable.merge([
        RemoteConfigService.instance.state,
        BillingService.instance.state,
      ]),
      child: widget.child,
      builder: (context, home) {
        final config = RemoteConfigService.instance.state.value;
        final show =
            onHome &&
            !config.blocksAccess &&
            config.hasOptionalUpdate &&
            config.latestVersion != _dismissedVersion &&
            !BillingService.instance.state.value.purchasePending;
        void dismiss() =>
            setState(() => _dismissedVersion = config.latestVersion);
        return PopScope(
          canPop: !show,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && show) dismiss();
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeFocus(excluding: show, child: home!),
              if (show)
                UpdatePopup(
                  key: ValueKey(config.latestVersion),
                  config: config,
                  onLater: dismiss,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _BlockingNoticeScreen extends StatelessWidget {
  const _BlockingNoticeScreen({
    required this.icon,
    required this.title,
    required this.message,
    this.paymentStatus,
    this.primaryLabel,
    this.onPrimaryTap,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? paymentStatus;
  final String? primaryLabel;
  final VoidCallback? onPrimaryTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 56, color: colors.primary),
                        const SizedBox(height: 16),
                        Text(
                          title,
                          style: theme.textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          message,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        if (paymentStatus case final status?) ...[
                          const SizedBox(height: 12),
                          Text(status, textAlign: TextAlign.center),
                        ],
                        const SizedBox(height: 22),
                        if (primaryLabel != null)
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: onPrimaryTap,
                              child: Text(primaryLabel!),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
