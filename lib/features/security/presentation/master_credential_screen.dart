import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/security/biometric_auth_service.dart';
import '../../../core/security/flutter_secure_master_credential_store.dart';
import '../../../core/security/master_credential_service.dart';
import '../../../core/profiles/profile_access_scope.dart';

/// Setup and verification UI for the master credential.
/// This screen verifies a password; it does not yet unlock SQLCipher keys.
class MasterCredentialScreen extends StatefulWidget {
  const MasterCredentialScreen({super.key});

  @override
  State<MasterCredentialScreen> createState() => _MasterCredentialScreenState();
}

class _MasterCredentialScreenState extends State<MasterCredentialScreen> {
  late final MasterCredentialService _credentials;
  late final BiometricAuthService _biometrics;
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  final _currentRotationPassword = TextEditingController();
  final _newRotationPassword = TextEditingController();
  final _confirmRotationPassword = TextEditingController();
  bool _configured = false;
  bool _loading = true;
  bool _busy = false;
  bool _showPassword = false;
  bool _showConfirmation = false;
  bool _biometricAvailable = false;
  String? _message;
  String? _rotationMessage;
  bool _rotationBusy = false;
  bool _auditBusy = false;
  String? _auditMessage;

  @override
  void initState() {
    super.initState();
    _credentials = MasterCredentialService(
      store: FlutterSecureMasterCredentialStore(),
    );
    _biometrics = BiometricAuthService();
    _load();
  }

  Future<void> _load() async {
    try {
      final configured = await _credentials.isConfigured;
      final biometricAvailable = await _biometrics.isAvailable;
      if (!mounted) return;
      setState(() {
        _configured = configured;
        _biometricAvailable = biometricAvailable;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message = 'Could not read security settings. Please try again.';
      });
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_configured) {
        final valid = await _credentials.verify(_password.text);
        if (!mounted) return;
        setState(() => _message = valid
            ? 'Master password verified. Database-key unlocking is not connected yet.'
            : 'Incorrect master password. Try again or use recovery.');
      } else {
        if (_password.text != _confirmation.text) {
          setState(() => _message = 'The passwords do not match.');
          return;
        }
        await _credentials.setMasterPassword(_password.text);
        if (!mounted) return;
        setState(() {
          _configured = true;
          _password.clear();
          _confirmation.clear();
          _message =
              'Master password created. Keep your offline recovery key safe.';
        });
      }
    } on ArgumentError catch (error) {
      if (!mounted) return;
      setState(() => _message = error.message.toString());
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() => _message = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _message =
          'Security operation failed. No password was displayed or logged.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotateMasterPassword() async {
    FocusScope.of(context).unfocus();
    if (_newRotationPassword.text != _confirmRotationPassword.text) {
      setState(() => _rotationMessage = 'The new passwords do not match.');
      _currentRotationPassword.clear();
      _newRotationPassword.clear();
      _confirmRotationPassword.clear();
      return;
    }
    setState(() {
      _rotationBusy = true;
      _rotationMessage = null;
    });
    try {
      final scope = ProfileAccessScope.of(context);
      await scope.passwordRotation.rotate(
        currentPassword: _currentRotationPassword.text,
        newPassword: _newRotationPassword.text,
      );
      if (!mounted) return;
      setState(() {
        _rotationMessage =
            'Master password changed. Use the new password for every profile.';
        _currentRotationPassword.clear();
        _newRotationPassword.clear();
        _confirmRotationPassword.clear();
        _password.clear();
        _confirmation.clear();
      });
    } on ArgumentError catch (error) {
      if (!mounted) return;
      setState(() => _rotationMessage = error.message.toString());
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() => _rotationMessage = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _rotationMessage =
          'Password change could not be completed. Check recovery status before retrying.');
    } finally {
      if (mounted) setState(() => _rotationBusy = false);
      _currentRotationPassword.clear();
      _newRotationPassword.clear();
      _confirmRotationPassword.clear();
    }
  }

  Future<void> _auditProfileKeys() async {
    setState(() {
      _auditBusy = true;
      _auditMessage = null;
    });
    try {
      final audit = await ProfileAccessScope.of(context)
          .passwordRotation
          .auditKeyInventory();
      if (!mounted) return;
      setState(() {
        _auditMessage = audit.isConsistent
            ? 'Profile key inventory is consistent. ${audit.registryProfileIds.length} profiles checked.'
            : 'Inventory needs attention: ${audit.profilesMissingEnvelopes.length} registered profiles have no wrapped key, and ${audit.orphanedEnvelopes.length} wrapped-key records have no matching profile. No records were deleted.';
      });
    } on UnsupportedError catch (error) {
      if (!mounted) return;
      setState(() => _auditMessage = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _auditMessage =
          'Profile key inventory could not be checked. No key records were changed.');
    } finally {
      if (mounted) setState(() => _auditBusy = false);
    }
  }

  Future<void> _tryBiometric() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await _biometrics.authenticate();
    if (!mounted) return;
    setState(() {
      _message = result == BiometricStatus.authenticated
          ? 'Biometric check passed. Secure database-key unlocking is not connected yet.'
          : 'Biometric authentication did not complete. Use your master password or recovery key.';
      _busy = false;
    });
  }

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    _currentRotationPassword.dispose();
    _newRotationPassword.dispose();
    _confirmRotationPassword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Master Password & Unlock')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Icon(Icons.shield_outlined, size: 48),
                  const SizedBox(height: 14),
                  Text(
                    _configured
                        ? 'Verify your master password'
                        : 'Create your master password',
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(_configured
                      ? 'Enter your master password. If you cannot use it, use your offline recovery key.'
                      : 'Use at least 10 characters. Your password is not stored as plain text.'),
                  const SizedBox(height: 22),
                  TextField(
                    controller: _password,
                    obscureText: !_showPassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: 'Master password',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                        icon: Icon(_showPassword
                            ? Icons.visibility_off
                            : Icons.visibility),
                      ),
                    ),
                  ),
                  if (!_configured) ...[
                    const SizedBox(height: 14),
                    TextField(
                      controller: _confirmation,
                      obscureText: !_showConfirmation,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: 'Confirm master password',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                              () => _showConfirmation = !_showConfirmation),
                          icon: Icon(_showConfirmation
                              ? Icons.visibility_off
                              : Icons.visibility),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _busy ? null : _submit,
                    icon: Icon(
                        _configured ? Icons.lock_open : Icons.lock_outline),
                    label: Text(_configured
                        ? 'Verify master password'
                        : 'Create master password'),
                  ),
                  if (_configured) ...[
                    const SizedBox(height: 24),
                    const Divider(),
                    Text(
                      'Change master password',
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'All registered profiles with encrypted database keys, including archived profiles, will be re-wrapped. Existing database encryption keys and encrypted backups are not changed.',
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _currentRotationPassword,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(
                        labelText: 'Current master password',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _newRotationPassword,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(
                        labelText:
                            'New master password (at least 10 characters)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _confirmRotationPassword,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(
                        labelText: 'Confirm new master password',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed:
                          _busy || _rotationBusy ? null : _rotateMasterPassword,
                      icon: const Icon(Icons.password),
                      label: const Text('Change master password'),
                    ),
                    if (_rotationBusy) ...[
                      const SizedBox(height: 10),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 6),
                      const Text('Re-wrapping profile keys securely…',
                          textAlign: TextAlign.center),
                    ],
                    if (_rotationMessage != null) ...[
                      const SizedBox(height: 12),
                      Semantics(
                          liveRegion: true, child: Text(_rotationMessage!)),
                    ],
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      onPressed: _auditBusy || _rotationBusy
                          ? null
                          : _auditProfileKeys,
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('Audit profile key inventory'),
                    ),
                    if (_auditBusy) ...[
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(),
                    ],
                    if (_auditMessage != null) ...[
                      const SizedBox(height: 10),
                      Semantics(liveRegion: true, child: Text(_auditMessage!)),
                    ],
                  ],
                  if (_configured && _biometricAvailable) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _tryBiometric,
                      icon: const Icon(Icons.fingerprint),
                      label: const Text('Try biometric authentication'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: () => context.push('/security/recovery'),
                    icon: const Icon(Icons.key_outlined),
                    label: const Text('Use offline recovery key'),
                  ),
                  if (_busy) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                  if (_message != null) ...[
                    const SizedBox(height: 16),
                    Semantics(liveRegion: true, child: Text(_message!)),
                  ],
                  const SizedBox(height: 20),
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Security status: password verification and profile-key rotation are available. A successful password change re-wraps registered profile keys; app unlock remains a separate database-session operation.',
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
