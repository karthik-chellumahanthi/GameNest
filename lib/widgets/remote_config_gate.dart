import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/remote_config_service.dart';
import '../services/billing_service.dart';

/// Wraps the root screen to enforce Firebase Remote Config maintenance mode,
/// mandatory version updates, and optional update notifications.
class RemoteConfigGate extends StatefulWidget {
  const RemoteConfigGate({super.key, required this.child});

  final Widget child;

  @override
  State<RemoteConfigGate> createState() => _RemoteConfigGateState();
}

class _RemoteConfigGateState extends State<RemoteConfigGate> {
  bool _retrying = false;
  bool _dismissedSoftUpdate = false;

  Future<void> _retryFetch() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await RemoteConfigService.instance.refresh();
    } finally {
      if (mounted) {
        setState(() => _retrying = false);
      }
    }
  }

  Future<void> _openPlayStore(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    try {
      if (uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // The device may not have an application that can open this URL.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not open Google Play Store on this device.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RemoteConfigSnapshot>(
      valueListenable: RemoteConfigService.instance.state,
      builder: (context, config, _) {
        if (config.blocksAccess) {
          // Google Play owns the payment UI. The global purchase stream keeps
          // verifying transactions even while navigation is blocked.
          return ValueListenableBuilder<BillingState>(
            valueListenable: BillingService.instance.state,
            builder: (context, billing, _) => Stack(
              fit: StackFit.expand,
              children: [
                Offstage(offstage: true, child: ExcludeFocus(child: TickerMode(enabled: false, child: widget.child))),
                if (billing.purchasePending)
                  const _BlockingNoticeScreen(
                    icon: Icons.hourglass_top,
                    title: 'Payment in progress',
                    message: 'Google Play is processing your purchase. You can finish the payment in Google Play. Your account will update after verification.',
                  )
                else if (config.maintenanceMode)
                  _BlockingNoticeScreen(
            icon: Icons.engineering_rounded,
            title: 'Under Maintenance',
            message: config.maintenanceMessage,
            paymentStatus: billing.errorMessage ?? billing.noticeMessage,
            primaryLabel: _retrying ? 'Checking...' : 'Retry',
            onPrimaryTap: _retrying ? null : _retryFetch,
                  )
                else
                  _BlockingNoticeScreen(
            icon: Icons.system_update_rounded,
            title: 'Update Required',
            paymentStatus: billing.errorMessage ?? billing.noticeMessage,
            message:
                'Update GameNest on Google Play to continue.',
            primaryLabel: 'Update on Google Play',
            onPrimaryTap: () => _openPlayStore(config.playstoreUrl),
            secondaryLabel: _retrying ? 'Checking...' : 'Check Again',
            onSecondaryTap: _retrying ? null : _retryFetch,
                  ),
              ],
            ),
          );
        }

        if (!_dismissedSoftUpdate && config.hasOptionalUpdate) {
          return Column(
            children: [
              Material(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.system_update_alt_rounded,
                          size: 20,
                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'GameNest ${config.latestVersion} is available on Google Play.',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onPrimaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              setState(() => _dismissedSoftUpdate = true),
                          child: const Text('Later'),
                        ),
                        FilledButton.tonal(
                          onPressed: () => _openPlayStore(config.playstoreUrl),
                          child: const Text('Update'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(child: widget.child),
            ],
          );
        }

        return widget.child;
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
    this.secondaryLabel,
    this.onSecondaryTap,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? paymentStatus;
  final String? primaryLabel;
  final VoidCallback? onPrimaryTap;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryTap;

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
                        if (primaryLabel != null) SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: onPrimaryTap,
                            child: Text(primaryLabel!),
                          ),
                        ),
                        if (secondaryLabel != null) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton(
                              onPressed: onSecondaryTap,
                              child: Text(secondaryLabel!),
                            ),
                          ),
                        ],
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

