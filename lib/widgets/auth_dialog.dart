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
        setState(() => _submitting = false);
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

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.message case final msg?) ...[
                Text(
                  msg,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_mode != _AuthViewMode.forgotPassword) ...[
                OutlinedButton.icon(
                  onPressed: _submitting ? null : _submitGoogle,
                  icon: const Icon(Icons.g_mobiledata_rounded, size: 24),
                  label: const Text('Continue with Google'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'or with email',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 8),
                SegmentedButton<_AuthViewMode>(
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
                const SizedBox(height: 10),
              ],
              if (_mode == _AuthViewMode.signUp) ...[
                TextField(
                  controller: _nameController,
                  enabled: !_submitting,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Player name (optional)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _emailController,
                enabled: !_submitting,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: _mode == _AuthViewMode.forgotPassword
                    ? TextInputAction.done
                    : TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (_mode != _AuthViewMode.forgotPassword) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _passwordController,
                  enabled: !_submitting,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submitEmailAction(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: IconButton(
                      tooltip:
                          _obscurePassword ? 'Show password' : 'Hide password',
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
              ],
              if (_mode == _AuthViewMode.signIn) ...[
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _submitting
                        ? null
                        : () => _switchMode(_AuthViewMode.forgotPassword),
                    child: const Text('Forgot password?'),
                  ),
                ),
              ],
              if (_mode == _AuthViewMode.forgotPassword) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _submitting
                        ? null
                        : () => _switchMode(_AuthViewMode.signIn),
                    child: const Text('Back to sign in'),
                  ),
                ),
              ],
              if (_errorMessage case final error?) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    error,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                ),
              ],
              if (_infoMessage case final info?) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    info,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submitEmailAction,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(switch (_mode) {
                  _AuthViewMode.signUp => 'Create Account',
                  _AuthViewMode.signIn => 'Sign In',
                  _AuthViewMode.forgotPassword => 'Send Reset Email',
                }),
        ),
      ],
    );
  }
}

