import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/security/flutter_secure_registry_key_provider.dart';
import '../../../core/security/registry_recovery_manager.dart';
import '../../../core/security/recovery_acknowledgement_store.dart';

/// Recovery-key setup and recovery screen.
///
/// The unacknowledged secret is held in platform-protected secure storage so setup
/// can resume after interruption. It is cleared after offline storage is confirmed.
class RecoveryKeyScreen extends StatefulWidget {
  const RecoveryKeyScreen({super.key});

  @override
  State<RecoveryKeyScreen> createState() => _RecoveryKeyScreenState();
}

class _RecoveryKeyScreenState extends State<RecoveryKeyScreen> {
  late final RegistryRecoveryManager _manager;
  late final RecoveryAcknowledgementStore _acknowledgements;
  bool _acknowledged = false;
  bool _checkingAcknowledgement = true;
  final _recoveryController = TextEditingController();
  String? _newRecoveryKey;
  bool _savedOffline = false;
  bool _busy = false;
  bool _showInput = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _manager = RegistryRecoveryManager(
      keyStore: FlutterSecureRegistryKeyProvider(),
    );
    _acknowledgements = RecoveryAcknowledgementStore();
    _loadAcknowledgement();
  }

  Future<void> _loadAcknowledgement() async {
    try {
      final value = await _acknowledgements.isAcknowledged();
      final pendingKey = value ? null : await _manager.pendingRecoveryKey();
      if (!mounted) return;
      setState(() {
        _acknowledged = value;
        _newRecoveryKey = pendingKey;
        _checkingAcknowledgement = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _checkingAcknowledgement = false;
        _message = 'Could not verify recovery-key setup status.';
      });
    }
  }

  @override
  void dispose() {
    _recoveryController.dispose();
    _newRecoveryKey = null;
    super.dispose();
  }

  Future<void> _createKey() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final key = await _manager.createRecoveryKey();
      if (!mounted) return;
      setState(() {
        _newRecoveryKey = key;
        _savedOffline = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _message = _safeMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmOfflineStorage() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _acknowledgements.markAcknowledged();
      await _manager.acknowledgeRecoveryKey();
      if (!mounted) return;
      setState(() {
        _acknowledged = true;
        _newRecoveryKey = null;
        _message = 'Registry recovery key setup acknowledged.';
      });
      if (_isFirstRun) context.go('/dashboard');
    } catch (_) {
      if (!mounted) return;
      setState(() => _message =
          'Could not finish saving the acknowledgement. Keep this screen open and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recover() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _manager.recoverWithKey(_recoveryController.text);
      if (!mounted) return;
      _recoveryController.clear();
      setState(() => _message =
          'Recovery key accepted. Registry key restored to secure storage.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _message =
          'Recovery failed. Check the key and recovery file, then try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _isFirstRun =>
      GoRouterState.of(context).uri.queryParameters['firstRun'] == '1';

  void _continueFirstRun() {
    if (_isFirstRun) context.go('/dashboard');
  }

  String _safeMessage(Object error) {
    if (error is StateError) return error.message;
    return 'Could not create a recovery key. Please try again.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Offline Recovery Key')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(Icons.key_rounded, size: 44),
            const SizedBox(height: 12),
            Text('Protect access to your encrypted profiles',
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text(
              'Your recovery key can restore the encrypted profile-registry key if secure storage is lost. Keep it offline and private.',
            ),
            const SizedBox(height: 20),
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'Important: this recovery key protects the encrypted profile registry only. It does not restore the SQLCipher keys or financial databases inside your profiles. Complete profile-data recovery is not yet available, so keep separate verified profile backups. Do not treat this key alone as a full-data recovery plan.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (_checkingAcknowledgement) ...[
              const LinearProgressIndicator(),
            ] else if (_acknowledged) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: const Text('Offline recovery key acknowledged'),
                  subtitle: const Text(
                    'A recovery key was confirmed as stored offline. Keep your physical copy safe. This covers the registry only, not profile database keys.',
                  ),
                ),
              ),
              if (_isFirstRun) ...[
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _continueFirstRun,
                  child: const Text('Continue to My Money Manager'),
                ),
              ],
            ] else if (_newRecoveryKey == null) ...[
              FilledButton.icon(
                onPressed: _busy ? null : _createKey,
                icon: const Icon(Icons.add_moderator_outlined),
                label: const Text('Create offline recovery key'),
              ),
              const SizedBox(height: 12),
              Text(
                'The key remains available in protected device storage until you confirm that you have saved an offline copy. An existing recovery key is never replaced automatically.',
                style: theme.textTheme.bodySmall,
              ),
            ] else ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              color: Colors.amber),
                          SizedBox(width: 8),
                          Expanded(
                              child: Text(
                                  'Write this key down and store it offline.')),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SelectableText(
                        _newRecoveryKey!,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Do not share this key or store it in screenshots, messages, email, or cloud notes. Until you confirm offline storage, it remains available here so you can safely resume setup if the app closes.',
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _savedOffline,
                        onChanged: (value) =>
                            setState(() => _savedOffline = value ?? false),
                        title: const Text(
                            'I have written down and stored this key offline.'),
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                      FilledButton(
                        onPressed: _savedOffline && !_busy
                            ? _confirmOfflineStorage
                            : null,
                        child: const Text('Confirm offline storage'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_isFirstRun) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : _continueFirstRun,
                child: const Text('Continue without registry recovery'),
              ),
            ],
            const SizedBox(height: 28),
            Text('Recover on this device', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
              'Use the offline key with its matching recovery envelope. Recovery on a new device also requires the envelope to be included in a future backup or securely transferred.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _recoveryController,
              obscureText: !_showInput,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.none,
              decoration: InputDecoration(
                labelText: '43-character recovery key',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _showInput = !_showInput),
                  icon: Icon(
                      _showInput ? Icons.visibility_off : Icons.visibility),
                  tooltip: _showInput ? 'Hide key' : 'Show key',
                ),
              ),
            ),
            const SizedBox(height: 10),
            AnimatedBuilder(
              animation: _recoveryController,
              builder: (context, _) => OutlinedButton.icon(
                onPressed: _busy || _recoveryController.text.trim().isEmpty
                    ? null
                    : _recover,
                icon: const Icon(Icons.lock_open_outlined),
                label: const Text('Restore registry key'),
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
            ],
            if (_message != null) ...[
              const SizedBox(height: 16),
              Semantics(liveRegion: true, child: Text(_message!)),
            ],
          ],
        ),
      ),
    );
  }
}
