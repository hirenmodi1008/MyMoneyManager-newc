import 'package:flutter/material.dart';

import 'profile_database_verification_screen.dart';

import '../../../core/profiles/encrypted_file_profile_registry_store.dart';
import '../../../core/profiles/profile_registry.dart';
import '../../../core/security/flutter_secure_master_credential_store.dart';
import '../../../core/security/flutter_secure_profile_key_envelope_store.dart';
import '../../../core/security/flutter_secure_profile_key_store.dart';
import '../../../core/security/flutter_secure_registry_key_provider.dart';
import '../../../core/security/master_credential_service.dart';
import '../../../core/security/profile_key_envelope_service.dart';
import '../../../core/security/profile_key_migrator.dart';
import '../../../core/security/profile_migration_manager.dart';

/// Operational dashboard for inspecting and migrating legacy profile keys.
/// It does not create missing keys or alter SQLCipher database contents.
class ProfileMigrationDashboardScreen extends StatefulWidget {
  const ProfileMigrationDashboardScreen({super.key});

  @override
  State<ProfileMigrationDashboardScreen> createState() =>
      _ProfileMigrationDashboardScreenState();
}

class _ProfileMigrationDashboardScreenState
    extends State<ProfileMigrationDashboardScreen> {
  late final MasterCredentialService _credentials;
  late final ProfileMigrationManager _manager;
  List<ProfileMigrationItem> _items = const [];
  final Map<String, ProfileMigrationProgress> _progressByName = {};
  bool _loading = true;
  bool _running = false;
  String? _error;
  ProfileMigrationSummary? _summary;

  @override
  void initState() {
    super.initState();
    final secureStorage = FlutterSecureMasterCredentialStore();
    _credentials = MasterCredentialService(store: secureStorage);
    final registry = ProfileRegistry(EncryptedFileProfileRegistryStore(
      keyProvider: FlutterSecureRegistryKeyProvider(),
    ));
    final envelopeService = ProfileKeyEnvelopeService(
      credentialStore: secureStorage,
      envelopeStore: FlutterSecureProfileKeyEnvelopeStore(),
    );
    _manager = ProfileMigrationManager(
      registry: registry,
      legacyKeyStore: FlutterSecureProfileKeyStore(),
      envelopes: envelopeService,
      migrator: ProfileKeyMigrator(
        legacyKeyStore: FlutterSecureProfileKeyStore(),
        envelopes: envelopeService,
        credentials: _credentials,
      ),
    );
    _inspect();
  }

  Future<void> _inspect() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _manager.inspect(includeArchived: true);
      if (!mounted) return;
      setState(() => _items = items);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Profile registry could not be read: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _startMigration() async {
    final password = await _askForMasterPassword();
    if (password == null || !mounted) return;
    setState(() {
      _running = true;
      _error = null;
      _summary = null;
      _progressByName.clear();
    });
    try {
      final summary = await _manager.migrateAll(
        masterPassword: password,
        includeArchived: true,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() => _progressByName[progress.profileName] = progress);
        },
      );
      if (!mounted) return;
      setState(() => _summary = summary);
      await _inspect();
    } catch (error) {
      if (mounted)
        setState(() => _error = 'Migration could not complete: $error');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<String?> _askForMasterPassword() async {
    final controller = TextEditingController();
    var obscure = true;
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: !_running,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Confirm master password'),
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
                icon: Icon(obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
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
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null || result.isEmpty) return null;
    final valid = await _credentials.verify(result);
    if (!valid && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Incorrect master password. No keys were migrated.')),
      );
      return null;
    }
    return valid ? result : null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final legacy = _items
        .where((e) => e.status == ProfileMigrationStatus.legacyKeyOnly)
        .length;
    final verified = _items
        .where((e) => e.status == ProfileMigrationStatus.envelopeOnly)
        .length;
    final review = _items
        .where((e) =>
            e.status == ProfileMigrationStatus.bothPresentNeedsVerification)
        .length;
    final missing = _items
        .where((e) => e.status == ProfileMigrationStatus.noKeyFound)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile key migration'),
        actions: [
          IconButton(
            tooltip: 'Refresh status',
            onPressed: _loading || _running ? null : _inspect,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('Migration overview',
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(
                    'Inspect legacy profile keys and move them into master-password-protected envelopes. Database files are not rewritten.',
                    style: theme.textTheme.bodyMedium),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount:
                      MediaQuery.sizeOf(context).width > 600 ? 4 : 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.8,
                  children: [
                    _CountCard(
                        label: 'Legacy only',
                        count: legacy,
                        icon: Icons.key_outlined),
                    _CountCard(
                        label: 'Envelope only',
                        count: verified,
                        icon: Icons.verified_user_outlined),
                    _CountCard(
                        label: 'Needs verification',
                        count: review,
                        icon: Icons.pending_outlined),
                    _CountCard(
                        label: 'No key found',
                        count: missing,
                        icon: Icons.warning_amber_outlined),
                  ],
                ),
                const SizedBox(height: 16),
                if (_error != null)
                  _MessageCard(message: _error!, isError: true),
                if (_summary != null)
                  _MessageCard(
                    message:
                        'Run finished. Migrated: ${_summary!.migrated}, already migrated: ${_summary!.alreadyMigrated}, failed: ${_summary!.failed}, no key found: ${_summary!.noKeyFound}.',
                  ),
                if (_running) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Text(
                      '${_progressByName.length} of ${_items.length} profiles processed'),
                  const SizedBox(height: 12),
                ],
                OutlinedButton.icon(
                  onPressed: _running
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  const ProfileDatabaseVerificationScreen(),
                            ),
                          ),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('Verify profile databases'),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed:
                      _running || _items.isEmpty ? null : _startMigration,
                  icon: _running
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.lock_reset_outlined),
                  label: Text(_running
                      ? 'Migration running'
                      : 'Migrate / retry eligible profiles'),
                ),
                const SizedBox(height: 8),
                Text(
                    'Retry runs the safe migration scan again. Already-migrated profiles are skipped; profiles with no key are never assigned a new key.',
                    style: theme.textTheme.bodySmall),
                const SizedBox(height: 20),
                Text('Profiles',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (_items.isEmpty)
                  const _MessageCard(
                      message:
                          'No profiles were found in the encrypted profile registry.'),
                for (final item in _items) ...[
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                          child: Icon(item.profile.isArchived
                              ? Icons.archive_outlined
                              : Icons.account_circle_outlined)),
                      title: Text(item.profile.name),
                      subtitle: Text(_statusLabel(item.status) +
                          (item.profile.isArchived ? ' • Archived' : '') +
                          (item.error == null ? '' : '\n${item.error}')),
                      isThreeLine: item.error != null,
                      trailing: _trailingFor(item, theme),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                const SizedBox(height: 12),
                const _MessageCard(
                  message:
                      'Safety note: do not uninstall the previous app or clear its secure storage until every required profile has been migrated and independently verified. This screen does not prove that each SQLCipher database can be opened.',
                ),
              ],
            ),
    );
  }

  Widget _trailingFor(ProfileMigrationItem item, ThemeData theme) {
    final progress = _progressByName[item.profile.name];
    if (progress == null) return Icon(_statusIcon(item.status));
    return Icon(
      progress.succeeded ? Icons.check_circle_outline : Icons.error_outline,
      color: progress.succeeded
          ? theme.colorScheme.primary
          : theme.colorScheme.error,
    );
  }

  String _statusLabel(ProfileMigrationStatus status) => switch (status) {
        ProfileMigrationStatus.legacyKeyOnly =>
          'Legacy key found • migration available',
        ProfileMigrationStatus.envelopeOnly =>
          'Encrypted envelope found • no migration needed',
        ProfileMigrationStatus.bothPresentNeedsVerification =>
          'Both key forms found • verification and safe cleanup needed',
        ProfileMigrationStatus.noKeyFound =>
          'No key found • manual recovery required',
      };

  IconData _statusIcon(ProfileMigrationStatus status) => switch (status) {
        ProfileMigrationStatus.legacyKeyOnly => Icons.key_outlined,
        ProfileMigrationStatus.envelopeOnly => Icons.verified_outlined,
        ProfileMigrationStatus.bothPresentNeedsVerification =>
          Icons.pending_outlined,
        ProfileMigrationStatus.noKeyFound => Icons.warning_amber_outlined,
      };
}

class _CountCard extends StatelessWidget {
  const _CountCard(
      {required this.label, required this.count, required this.icon});
  final String label;
  final int count;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                  Text('$count',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                ])),
          ]),
        ),
      );
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({required this.message, this.isError = false});
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) => Card(
        color: isError ? Theme.of(context).colorScheme.errorContainer : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
        ),
      );
}
