import 'package:flutter/material.dart';

import '../../../core/database/sqlcipher_profile_database_factory.dart';
import '../../../core/profiles/encrypted_file_profile_registry_store.dart';
import '../../../core/profiles/profile_registry.dart';
import '../../../core/security/flutter_secure_master_credential_store.dart';
import '../../../core/security/flutter_secure_profile_key_envelope_store.dart';
import '../../../core/security/flutter_secure_registry_key_provider.dart';
import '../../../core/security/master_credential_service.dart';
import '../../../core/security/profile_database_key_verifier.dart';
import '../../../core/security/profile_key_envelope_service.dart';

/// Read-only verification UI. It opens each existing database with its
/// envelope key, checks ownership/integrity, and closes the handle.
class ProfileDatabaseVerificationScreen extends StatefulWidget {
  const ProfileDatabaseVerificationScreen({super.key});

  @override
  State<ProfileDatabaseVerificationScreen> createState() =>
      _ProfileDatabaseVerificationScreenState();
}

class _ProfileDatabaseVerificationScreenState
    extends State<ProfileDatabaseVerificationScreen> {
  late final MasterCredentialService _credentials;
  late final ProfileDatabaseKeyVerifier _verifier;
  final _progress = ValueNotifier<_VerificationProgress?>(null);

  bool _running = false;
  String? _error;
  ProfileDatabaseVerificationSummary? _summary;

  @override
  void initState() {
    super.initState();
    final credentialStore = FlutterSecureMasterCredentialStore();
    _credentials = MasterCredentialService(store: credentialStore);
    final registry = ProfileRegistry(
      EncryptedFileProfileRegistryStore(
        keyProvider: FlutterSecureRegistryKeyProvider(),
      ),
    );
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: FlutterSecureProfileKeyEnvelopeStore(),
    );
    _verifier = ProfileDatabaseKeyVerifier(
      registry: registry,
      credentials: _credentials,
      envelopes: envelopes,
      databaseFactory: SqlCipherProfileDatabaseFactory(),
    );
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final password = await _askForPassword();
    if (password == null || !mounted) return;
    setState(() {
      _running = true;
      _error = null;
      _summary = null;
    });
    _progress.value = null;
    try {
      final summary = await _verifier.verifyAll(
        masterPassword: password,
        includeArchived: true,
        onProgress: (completed, total, profileName) {
          _progress.value = _VerificationProgress(
            completed: completed,
            total: total,
            profileName: profileName,
          );
        },
      );
      if (mounted) setState(() => _summary = summary);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Verification could not complete: $error');
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<String?> _askForPassword() async {
    final controller = TextEditingController();
    var obscure = true;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Verify master password'),
          content: TextField(
            controller: controller,
            autofocus: true,
            obscureText: obscure,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Master password',
              suffixIcon: IconButton(
                onPressed: () => setDialogState(() => obscure = !obscure),
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            onSubmitted: (_) =>
                Navigator.of(dialogContext).pop(controller.text),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: const Text('Verify'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null || result.isEmpty) return null;
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = _summary;
    return Scaffold(
      appBar: AppBar(title: const Text('Database key verification')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Read-only database check',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Each registered profile database is opened using its encrypted key envelope. '
            'The app checks SQLCipher integrity and profile ownership, then closes it. '
            'When secure storage supports key inventory, unregistered key envelopes are also reported. '
            'This check does not create, migrate, rewrite, or delete databases or keys.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _running ? null : _verify,
            icon: _running
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.fact_check_outlined),
            label:
                Text(_running ? 'Verification running' : 'Verify all profiles'),
          ),
          if (_running) ...[
            const SizedBox(height: 12),
            ValueListenableBuilder<_VerificationProgress?>(
              valueListenable: _progress,
              builder: (context, progress, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: progress == null || progress.total == 0
                        ? null
                        : progress.completed / progress.total,
                  ),
                  const SizedBox(height: 8),
                  Text(progress == null
                      ? 'Preparing profile list…'
                      : '${progress.completed} of ${progress.total}: ${progress.profileName}'),
                ],
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            _ResultMessage(message: _error!, isError: true),
          ],
          if (summary != null) ...[
            const SizedBox(height: 20),
            GridView.count(
              crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 3 : 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.9,
              children: [
                _SummaryCard(
                  label: 'Verified',
                  count: summary.verified,
                  icon: Icons.verified_outlined,
                ),
                _SummaryCard(
                  label: 'Missing envelope',
                  count: summary.missingEnvelope,
                  icon: Icons.key_off_outlined,
                ),
                _SummaryCard(
                  label: 'Orphaned keys',
                  count: summary.orphanedEnvelope,
                  icon: Icons.link_off_outlined,
                ),
                _SummaryCard(
                  label: 'Failed',
                  count: summary.failed,
                  icon: Icons.error_outline,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Profile results', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            if (summary.items.isEmpty)
              const _ResultMessage(message: 'No profiles were found.')
            else
              for (final item in summary.items)
                Card(
                  child: ListTile(
                    leading: Icon(
                      _statusIcon(item.status),
                      color: _statusColor(theme, item.status),
                    ),
                    title: Text(item.profileName),
                    subtitle: Text(
                      _statusLabel(item.status) +
                          (item.error == null ? '' : '\n${item.error}'),
                    ),
                    isThreeLine: item.error != null,
                  ),
                ),
          ],
        ],
      ),
    );
  }

  IconData _statusIcon(ProfileDatabaseVerificationStatus status) =>
      switch (status) {
        ProfileDatabaseVerificationStatus.verified => Icons.verified_outlined,
        ProfileDatabaseVerificationStatus.missingEnvelope =>
          Icons.key_off_outlined,
        ProfileDatabaseVerificationStatus.orphanedEnvelope =>
          Icons.link_off_outlined,
        ProfileDatabaseVerificationStatus.failed => Icons.error_outline,
      };

  Color _statusColor(
          ThemeData theme, ProfileDatabaseVerificationStatus status) =>
      switch (status) {
        ProfileDatabaseVerificationStatus.verified => theme.colorScheme.primary,
        ProfileDatabaseVerificationStatus.missingEnvelope =>
          theme.colorScheme.tertiary,
        ProfileDatabaseVerificationStatus.orphanedEnvelope =>
          theme.colorScheme.secondary,
        ProfileDatabaseVerificationStatus.failed => theme.colorScheme.error,
      };

  String _statusLabel(ProfileDatabaseVerificationStatus status) =>
      switch (status) {
        ProfileDatabaseVerificationStatus.verified =>
          'Database opened and integrity verified',
        ProfileDatabaseVerificationStatus.missingEnvelope =>
          'Encrypted key envelope is missing',
        ProfileDatabaseVerificationStatus.orphanedEnvelope =>
          'Key envelope has no registry profile',
        ProfileDatabaseVerificationStatus.failed =>
          'Database verification failed',
      };
}

class _VerificationProgress {
  const _VerificationProgress({
    required this.completed,
    required this.total,
    required this.profileName,
  });

  final int completed;
  final int total;
  final String profileName;
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.count,
    required this.icon,
  });

  final String label;
  final int count;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$count',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    Text(label, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _ResultMessage extends StatelessWidget {
  const _ResultMessage({required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) => Card(
        color: isError ? Theme.of(context).colorScheme.errorContainer : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(message),
        ),
      );
}
