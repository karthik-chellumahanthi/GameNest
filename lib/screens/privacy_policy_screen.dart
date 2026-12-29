import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/ad_service.dart';

class PrivacyPolicyButton extends StatelessWidget {
  const PrivacyPolicyButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(foregroundColor: Colors.white),
    icon: const Icon(Icons.privacy_tip_outlined, size: 20),
    label: const Text('Privacy Policy'),
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PrivacyPolicyScreen()),
    ),
  );
}

class PrivacyPolicyScreen extends StatefulWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  static const _email = 'karthikch834@gmail.com';
  final _policy = rootBundle.loadString('assets/legal/privacy_policy.txt');
  bool _opening = false;

  Future<void> _editChoices() async {
    if (_opening) return;
    setState(() => _opening = true);
    final success = await AdService.instance.showPrivacyOptions();
    if (!mounted) return;
    setState(() => _opening = false);
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open ad privacy choices. Please try again.'),
        ),
      );
    }
  }

  Future<void> _contact() async {
    try {
      if (await launchUrl(Uri(scheme: 'mailto', path: _email))) return;
    } catch (_) {
      // Fall back to a copyable address on phones with no email client.
    }
    if (!mounted) return;
    await Clipboard.setData(const ClipboardData(text: _email));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Support email copied to the clipboard.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: FutureBuilder<String>(
              future: _policy,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const SelectableText(
                    'For a copy of the policy, email $_email.',
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final sections = snapshot.data!
                    .trim()
                    .replaceAll('\r\n', '\n')
                    .split('\n\n');
                final header = sections.first.split('\n');
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(header.first, style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 4),
                    Text(header.last, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 14),
                    ValueListenableBuilder<bool>(
                      valueListenable:
                          AdService.instance.privacyOptionsRequired,
                      builder: (_, required, _) => required
                          ? FilledButton.tonalIcon(
                              onPressed: _opening ? null : _editChoices,
                              icon: const Icon(Icons.tune),
                              label: const Text('Ad privacy choices'),
                            )
                          : const SizedBox.shrink(),
                    ),
                    for (final section in sections.skip(1)) ...[
                      const SizedBox(height: 16),
                      Semantics(
                        header: true,
                        child: Text(
                          section.split('\n').first,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        section.substring(section.indexOf('\n') + 1),
                        style: theme.textTheme.bodyLarge?.copyWith(
                          height: 1.45,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _contact,
                      icon: const Icon(Icons.mail_outline),
                      label: const Text('Email GameNest support'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
