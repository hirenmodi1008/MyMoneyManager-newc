import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/security/app_session_manager.dart';
import '../../../core/security/master_credential_service.dart';

/// First-run onboarding. Existing installations continue through AppLockScreen.
class FirstLaunchSetupScreen extends StatefulWidget {
  const FirstLaunchSetupScreen({
    required this.credentials,
    required this.session,
    required this.onCredentialConfigured,
    super.key,
  });

  final MasterCredentialService credentials;
  final AppSessionManager session;
  final VoidCallback onCredentialConfigured;

  @override
  State<FirstLaunchSetupScreen> createState() => _FirstLaunchSetupScreenState();
}

class _FirstLaunchSetupScreenState extends State<FirstLaunchSetupScreen> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  final ValueNotifier<bool> _showPassword = ValueNotifier(false);
  final ValueNotifier<bool> _showConfirmation = ValueNotifier(false);
  bool _credentialCreated = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    _showPassword.dispose();
    _showConfirmation.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    FocusScope.of(context).unfocus();
    final password = _password.text;
    if (!_credentialCreated && password != _confirmation.text) {
      setState(() => _message = 'The passwords do not match.');
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });

    try {
      if (!_credentialCreated && !await widget.credentials.isConfigured) {
        await widget.credentials.setMasterPassword(password);
        _credentialCreated = true;
      }

      final unlocked = await widget.session.unlockWithMasterPassword(password);
      if (!mounted) return;
      if (!unlocked) {
        setState(() {
          _message =
              'Your password is saved, but the session could not be opened. Check the password and try again.';
          _credentialCreated = true;
        });
        return;
      }

      widget.onCredentialConfigured();
      _password.clear();
      _confirmation.clear();
      context.go('/profiles?firstRun=1');
    } on ArgumentError catch (error) {
      if (!mounted) return;
      setState(() => _message = error.message.toString());
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() => _message = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _message =
            'Setup could not be completed. Your existing data was not changed.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasExistingCredential = _credentialCreated;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                Icon(
                  Icons.account_balance_wallet_rounded,
                  size: 56,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 20),
                Text(
                  'Welcome to My Money Manager',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Create your master password to protect your financial workspace. Next, create your first profile.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                ValueListenableBuilder<bool>(
                  valueListenable: _showPassword,
                  builder: (context, showPassword, _) => TextField(
                    key: const ValueKey('first-launch-master-password'),
                    controller: _password,
                    obscureText: !showPassword,
                    keyboardType: TextInputType.visiblePassword,
                    textInputAction: hasExistingCredential
                        ? TextInputAction.done
                        : TextInputAction.next,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.newPassword],
                    smartDashesType: SmartDashesType.disabled,
                    smartQuotesType: SmartQuotesType.disabled,
                    decoration: InputDecoration(
                      labelText: 'Master password',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        onPressed: () => _showPassword.value = !showPassword,
                        icon: Icon(showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined),
                      ),
                    ),
                    onSubmitted: (_) {
                      if (hasExistingCredential) _continue();
                    },
                  ),
                ),
                if (!hasExistingCredential) ...[
                  const SizedBox(height: 14),
                  ValueListenableBuilder<bool>(
                    valueListenable: _showConfirmation,
                    builder: (context, showConfirmation, _) => TextField(
                      key: const ValueKey('first-launch-confirm-password'),
                      controller: _confirmation,
                      obscureText: !showConfirmation,
                      keyboardType: TextInputType.visiblePassword,
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.newPassword],
                      smartDashesType: SmartDashesType.disabled,
                      smartQuotesType: SmartQuotesType.disabled,
                      decoration: InputDecoration(
                        labelText: 'Confirm master password',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () =>
                              _showConfirmation.value = !showConfirmation,
                          icon: Icon(showConfirmation
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined),
                        ),
                      ),
                      onSubmitted: (_) => _continue(),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Use at least 10 characters. Your password is stored as a secure verifier, not plain text.',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                if (_message != null) ...[
                  const SizedBox(height: 16),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _message!,
                      style: TextStyle(color: theme.colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                AnimatedBuilder(
                  animation: Listenable.merge([_password, _confirmation]),
                  builder: (context, _) {
                    final passwordLength = _password.text.characters.length;
                    final passwordMeetsMinimum =
                        _password.text.runes.length >= 10;
                    final passwordsMatch = hasExistingCredential ||
                        (_confirmation.text.isNotEmpty &&
                            _password.text == _confirmation.text);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            '$passwordLength characters',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: _busy ||
                                  !passwordMeetsMinimum ||
                                  (!hasExistingCredential && !passwordsMatch)
                              ? null
                              : _continue,
                          child: _busy
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  hasExistingCredential
                                      ? 'Continue'
                                      : 'Create master password',
                                ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
