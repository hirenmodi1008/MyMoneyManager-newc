import 'package:flutter/material.dart';

import '../../../core/security/app_session_manager.dart';
import '../../../core/security/biometric_auth_service.dart';

class AppLockScreen extends StatefulWidget {
  const AppLockScreen({
    required this.session,
    required this.onUnlocked,
    super.key,
  });

  final AppSessionManager session;
  final VoidCallback onUnlocked;

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final _password = TextEditingController();
  final ValueNotifier<bool> _obscure = ValueNotifier(true);
  bool _showPasswordFallback = false;
  String? _message;

  @override
  void dispose() {
    _password.dispose();
    _obscure.dispose();
    super.dispose();
  }

  Future<void> _unlockPassword() async {
    final ok = await widget.session.unlockWithMasterPassword(_password.text);
    if (!mounted) return;
    setState(() {
      _message = ok ? null : 'Incorrect master password. Please try again.';
      if (ok) _password.clear();
    });
    if (ok) {
      // Close the active IME connection before navigation disposes the
      // password TextField. This avoids leaving a pending batch edit attached
      // to an EditableText that is being removed from the widget tree.
      FocusScope.of(context).unfocus();
      widget.onUnlocked();
    }
  }

  Future<void> _unlockBiometric() async {
    final result = await widget.session.unlockWithBiometrics();
    if (!mounted) return;
    if (result == BiometricStatus.authenticated) {
      widget.onUnlocked();
      return;
    }
    if (result != BiometricStatus.authenticated) {
      setState(() {
        _message = switch (result) {
          BiometricStatus.notAvailable =>
            'Biometric authentication is unavailable on this device.',
          BiometricStatus.notEnrolled =>
            'Set up fingerprint or face unlock in device settings, or use your master password.',
          BiometricStatus.cancelled =>
            'Biometric authentication was cancelled.',
          _ => 'Biometric authentication failed. Use your master password.',
        };
        _showPasswordFallback = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reason = widget.session.lockReason;
    final reasonText = switch (reason) {
      AppLockReason.initial => 'Unlock to open your financial workspace.',
      AppLockReason.background =>
        'The app was locked after going to the background.',
      AppLockReason.inactivity => 'The app was locked after inactivity.',
      AppLockReason.manual => 'Your app session is locked.',
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                Icon(Icons.lock_rounded,
                    size: 56, color: theme.colorScheme.primary),
                const SizedBox(height: 20),
                Text(
                  'My Money Manager',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(reasonText, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(
                  'After unlocking the app, select your profile and enter the master password to reopen its encrypted database.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 28),
                if (_message != null) ...[
                  Text(
                    _message!,
                    style: TextStyle(color: theme.colorScheme.error),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                ],
                if (!_showPasswordFallback)
                  FilledButton.icon(
                    onPressed: widget.session.isAuthenticating
                        ? null
                        : _unlockBiometric,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Unlock with biometrics'),
                  ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => setState(
                      () => _showPasswordFallback = !_showPasswordFallback),
                  child: Text(_showPasswordFallback
                      ? 'Hide password option'
                      : 'Use master password'),
                ),
                if (_showPasswordFallback) ...[
                  const SizedBox(height: 12),
                  ValueListenableBuilder<bool>(
                    valueListenable: _obscure,
                    builder: (context, obscure, _) => TextField(
                      controller: _password,
                      key: const ValueKey('app-lock-master-password'),
                      keyboardType: TextInputType.visiblePassword,
                      obscureText: obscure,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.password],
                      smartDashesType: SmartDashesType.disabled,
                      smartQuotesType: SmartQuotesType.disabled,
                      onSubmitted: (_) => _unlockPassword(),
                      decoration: InputDecoration(
                        labelText: 'Master password',
                        suffixIcon: IconButton(
                          onPressed: () => _obscure.value = !obscure,
                          icon: Icon(obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  AnimatedBuilder(
                    animation: _password,
                    builder: (context, _) => FilledButton(
                      onPressed: widget.session.isAuthenticating ||
                              _password.text.isEmpty
                          ? null
                          : _unlockPassword,
                      child: widget.session.isAuthenticating
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Unlock'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
