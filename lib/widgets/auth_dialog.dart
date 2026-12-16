import 'package:flutter/material.dart';

import '../services/account_service.dart';

enum _AuthViewMode { signUp, signIn, forgotPassword }

/// Opens the reusable GameNest authentication dialog (Email/Password with
/// Forgot Password + Continue with Google). Returns true if the user signed in.
Future<bool> showAuthDialog(
  BuildContext context, {
  String title = 'GameNest Account',
  String? message,
  bool initialSignUp = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => _AuthDialog(
      title: title,
      message: message,
      initialSignUp: initialSignUp,
    ),
  );
  return result == true;
}

class _AuthDialog extends StatefulWidget {
  const _AuthDialog({
    required this.title,
    this.message,
    required this.initialSignUp,
  });

  final String title;
  final String? message;
  final bool initialSignUp;

  @override
  State<_AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<_AuthDialog> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  late _AuthViewMode _mode;
  bool _submitting = false;
  bool _obscurePassword = true;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialSignUp ? _AuthViewMode.signUp : _AuthViewMode.signIn;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitGoogle() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      final outcome = await AccountService.instance.signInWithGoogle();
      if (!mounted) return;
      if (outcome == GoogleSignInOutcome.signedIn) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _submitting = false;
          _infoMessage =
              'Google sign-in did not complete. If no Google prompt appeared, check that a Google account is signed in on this device and Google Play Services is updated, or continue with Email & Password below.';
        });
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = AccountService.friendlyErrorMessage(err);
      });
    }
  }

  Future<void> _submitEmailAction() async {
    if (_submitting) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final name = _nameController.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorMessage = 'Please enter a valid email address.');
      return;
    }

    if (_mode == _AuthViewMode.forgotPassword) {
      setState(() {
        _submitting = true;
        _errorMessage = null;
        _infoMessage = null;
      });
      try {
        await AccountService.instance.sendPasswordResetEmail(email);
        if (!mounted) return;
        setState(() {
          _submitting = false;
          _infoMessage =
              'Password reset email sent to $email. Check your inbox and spam folder.';
        });
      } catch (err) {
        if (!mounted) return;
        setState(() {
          _submitting = false;
          _errorMessage = AccountService.friendlyErrorMessage(err);
        });
      }
      return;
    }

    if (password.length < 6) {
      setState(
        () => _errorMessage = 'Password must be at least 6 characters long.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
      _infoMessage = null;
    });
    try {
      if (_mode == _AuthViewMode.signUp) {
        await AccountService.instance.signUpWithEmail(
          email: email,
          password: password,
          displayName: name.isEmpty ? null : name,
        );
      } else {
        await AccountService.instance.signInWithEmail(
          email: email,
          password: password,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = AccountService.friendlyErrorMessage(err);
      });
    }
  }

  void _switchMode(_AuthViewMode nextMode) {
    setState(() {
      _mode = nextMode;
      _errorMessage = null;
      _infoMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final resetting = _mode == _AuthViewMode.forgotPassword;
    final signingUp = _mode == _AuthViewMode.signUp;
    final heading = resetting ? 'Reset password' : widget.title;
    final description = resetting
        ? 'Enter the email address you use for GameNest.'
        : widget.message;

    InputDecoration field(String label, IconData icon) => InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20),
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 408,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(
                color: colors.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                heading,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colors.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            color: colors.onPrimaryContainer,
                            onPressed: _submitting
                                ? null
                                : () => Navigator.of(context).pop(false),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      if (description != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            description,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!resetting) ...[
                      SegmentedButton<_AuthViewMode>(
                        expandedInsets: EdgeInsets.zero,
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: _AuthViewMode.signUp,
                            label: Text('Create account'),
                          ),
                          ButtonSegment(
                            value: _AuthViewMode.signIn,
                            label: Text('Sign in'),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: _submitting
                            ? null
                            : (selection) => _switchMode(selection.first),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: _submitting ? null : _submitGoogle,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.onSurface,
                          backgroundColor: colors.surfaceContainerLowest,
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          side: BorderSide(color: colors.outline),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: Image.asset(
                          'assets/auth/google_g.png',
                          width: 18,
                          height: 18,
                          excludeFromSemantics: true,
                        ),
                        label: const Text(
                          'Continue with Google',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          const Divider(),
                          ColoredBox(
                            color: colors.surface,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                'or with email',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (signingUp) ...[
                      TextField(
                        key: const ValueKey('auth-name'),
                        controller: _nameController,
                        enabled: !_submitting,
                        textInputAction: TextInputAction.next,
                        decoration: field(
                          'Player name (optional)',
                          Icons.person_outline,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      key: const ValueKey('auth-email'),
                      controller: _emailController,
                      enabled: !_submitting,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: resetting
                          ? TextInputAction.done
                          : TextInputAction.next,
                      onSubmitted: resetting
                          ? (_) => _submitEmailAction()
                          : null,
                      decoration: field('Email address', Icons.mail_outline),
                    ),
                    if (!resetting) ...[
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('auth-password'),
                        controller: _passwordController,
                        enabled: !_submitting,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submitEmailAction(),
                        decoration: field('Password', Icons.lock_outline)
                            .copyWith(
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                      ),
                    ],
                    if (_mode == _AuthViewMode.signIn)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _submitting
                              ? null
                              : () => _switchMode(_AuthViewMode.forgotPassword),
                          child: const Text('Forgot password?'),
                        ),
                      ),
                    if (_errorMessage != null || _infoMessage != null) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _errorMessage != null
                                ? colors.errorContainer
                                : colors.secondaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _errorMessage ?? _infoMessage!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: _errorMessage != null
                                  ? colors.onErrorContainer
                                  : colors.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: _submitting ? null : _submitEmailAction,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _submitting
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(switch (_mode) {
                              _AuthViewMode.signUp => 'Create Account',
                              _AuthViewMode.signIn => 'Sign In',
                              _AuthViewMode.forgotPassword =>
                                'Send Reset Email',
                            }),
                    ),
                    if (resetting)
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () => _switchMode(_AuthViewMode.signIn),
                        child: const Text('Back to sign in'),
                      ),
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
