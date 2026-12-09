import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/backup/backup_payload_archive.dart';
import '../../../core/backup/google_drive_backup_service.dart';
import '../../../core/backup/backup_restore_stager.dart';
import '../../../core/backup/backup_restore_integrity_verifier.dart';
import '../../../core/backup/backup_restore_commit_coordinator.dart';
import '../../../core/backup/profile_restore_commit_readiness_coordinator.dart';
import '../../../core/backup/profile_restore_execution_coordinator.dart';
import '../../../core/backup/backup_restore_crash_recovery.dart';
import '../../../core/backup/restore_recovery_preflight_guard.dart';
import '../../finance/data/encrypted_attachment_service.dart';
import '../../../core/backup/password_protected_backup_service.dart';
import '../../../core/profiles/profile_access_scope.dart';
import '../../../core/profiles/profile_id.dart';
import '../../../core/profiles/encrypted_file_profile_registry_store.dart';
import '../../../core/security/flutter_secure_registry_key_provider.dart';

/// Authenticates and inspects a backup, then offers an explicit confirmed
/// commit through the existing rollback-protected restore coordinators.
class ProfileBackupRestoreScreen extends StatefulWidget {
  const ProfileBackupRestoreScreen({super.key});

  @override
  State<ProfileBackupRestoreScreen> createState() =>
      _ProfileBackupRestoreScreenState();
}

class _ProfileBackupRestoreScreenState
    extends State<ProfileBackupRestoreScreen> {
  bool _working = false;
  String? _error;
  String? _status;
  String? _fileName;
  List<MapEntry<String, int>> _entries = const [];
  Directory? _verifiedStage;
  ProfileId? _verifiedProfileId;

  Future<String?> _askBackupPassword(
      {String title = 'Enter backup password',
      String label = 'Backup password'}) async {
    final controller = TextEditingController();
    var obscure = true;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            obscureText: obscure,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: label,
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
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(controller.text),
                child: const Text('Verify')),
          ],
        ),
      ),
    );
    controller.dispose();
    return result == null || result.isEmpty ? null : result;
  }

  Future<void> _inspectBackup(
      {Uint8List? remoteBytes, String? remoteFileName}) async {
    final scope = ProfileAccessScope.of(context);
    final profileIdValue = scope.databaseSession.activeProfileId?.value;
    if (profileIdValue == null) {
      setState(
          () => _error = 'Open the profile that this backup belongs to first.');
      return;
    }

    try {
      final fileArtifacts =
          await scope.databaseFactory.inspectRestoreArtifacts();
      if (fileArtifacts.isNotEmpty) {
        final profiles = fileArtifacts
            .map((item) => item.profileId.value)
            .join(', ');
        throw StateError(
          'Interrupted SQLCipher restore files need manual review for profiles: $profiles',
        );
      }
      final temporary = await getTemporaryDirectory();
      await RestoreRecoveryPreflightGuard(
        BackupRestorePendingJournalLookup(
          BackupRestoreCrashRecovery(databaseFactory: scope.databaseFactory),
        ),
      ).ensureNoPendingRecovery(
        stagingRoot: temporary,
        documentsDirectory: await getApplicationDocumentsDirectory(),
      );
    } catch (error) {
      if (mounted)
        setState(() => _error =
            'Resolve the previous restore recovery before starting another restore: $error');
      return;
    }

    final previousStage = _verifiedStage;
    _verifiedStage = null;
    _verifiedProfileId = null;
    if (previousStage != null && await previousStage.exists()) {
      await previousStage.delete(recursive: true);
    }

    String selectedFileName;
    Uint8List? bytes = remoteBytes;
    if (bytes == null) {
      final picked = await FilePicker.platform.pickFiles(
        dialogTitle: 'Select My Money Manager backup',
        type: FileType.custom,
        allowedExtensions: const ['mmbak'],
        allowMultiple: false,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty || !mounted) return;
      final file = picked.files.single;
      bytes = file.bytes;
      selectedFileName = file.name;
    } else {
      selectedFileName = remoteFileName ?? 'Google Drive backup.mmbak';
    }
    if (bytes == null || bytes.isEmpty) {
      setState(() => _error = 'The selected backup file could not be read.');
      return;
    }

    final password = await _askBackupPassword();
    if (password == null || !mounted) return;
    final masterPassword = await _askBackupPassword(
      title: 'Verify master password',
      label: 'Master password',
    );
    if (masterPassword == null || !mounted) return;
    setState(() {
      _working = true;
      _error = null;
      _status = 'Authenticating encrypted backup…';
      _entries = const [];
      _fileName = null;
    });

    Directory? stage;
    List<int>? databaseKey;
    List<int>? receiptKey;
    try {
      if (!await scope.credentials.verify(masterPassword)) {
        throw StateError('Master password verification failed.');
      }
      final profileId = ProfileId(profileIdValue);
      final payload = await PasswordProtectedBackupService().open(
        backup: bytes,
        expectedProfileId: profileId,
        password: password,
      );
      final archiveEntries = BackupPayloadArchive().decode(payload);
      final manifestBytes =
          archiveEntries[BackupRestoreStager.profileManifestName];
      if (manifestBytes == null ||
          !archiveEntries.containsKey(BackupRestoreStager.databaseName)) {
        throw const FormatException(
            'Backup is missing its profile manifest or database.');
      }
      final dynamic manifest = jsonDecode(utf8.decode(manifestBytes));
      if (manifest is! Map<String, dynamic> ||
          manifest['v'] != 1 ||
          manifest['profile_id'] != profileId.value ||
          manifest['database_entry'] != BackupRestoreStager.databaseName) {
        throw StateError(
            'Backup manifest does not match the currently open profile.');
      }
      for (final requiredEntry in [
        'keys/database-key.envelope',
        'keys/receipt-key.portable-envelope',
        'recovery/registry-recovery.envelope',
        'registry/profile.snapshot',
      ]) {
        if (!archiveEntries.containsKey(requiredEntry)) {
          throw FormatException(
              'Backup is missing required entry: $requiredEntry');
        }
      }

      await EncryptedFileProfileRegistryStore(
        keyProvider: FlutterSecureRegistryKeyProvider(),
      ).verifyProfileEncryptedSnapshot(
        archiveEntries['registry/profile.snapshot']!,
        expectedProfileId: profileId.value,
      );

      final temporary = await getTemporaryDirectory();
      stage = await BackupRestoreStager().stage(
        authenticatedPayload: payload,
        expectedProfileId: profileId,
        stagingRoot: temporary,
      );
      final archivedDatabaseEnvelope = utf8.decode(
        archiveEntries['keys/database-key.envelope']!,
      );
      databaseKey =
          await scope.databaseKeyEnvelopes.unwrapPortableDatabaseKeyEnvelope(
        profileId: profileId,
        envelope: archivedDatabaseEnvelope,
        verifiedMasterPassword: masterPassword,
      );
      final receiptEnvelopeBytes =
          archiveEntries['keys/receipt-key.portable-envelope']!;
      receiptKey = await decryptPortableReceiptKeyEnvelope(
        profileId: profileId,
        envelope: utf8.decode(receiptEnvelopeBytes),
        masterPassword: masterPassword,
      );
      final report = await BackupRestoreIntegrityVerifier().verify(
        stagingDirectory: stage,
        expectedProfileId: profileId,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      );
      final entrySummary = archiveEntries.entries
          .map((entry) => MapEntry(entry.key, entry.value.length))
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      if (!mounted) return;
      _verifiedStage = stage;
      _verifiedProfileId = profileId;
      stage = null;
      setState(() {
        _working = false;
        _fileName = selectedFileName;
        _entries = entrySummary;
        _status =
            'Backup verification passed: portable keys, encrypted registry snapshot, SQLCipher integrity, foreign-key checks, profile ownership, ${report.tableCounts.length} table counts, and ${report.verifiedAttachmentCount} encrypted receipt files authenticated. Staged data is ready. Live data has not changed yet.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = 'Backup verification failed: $error';
        _status = null;
      });
    } finally {
      if (databaseKey != null) databaseKey.fillRange(0, databaseKey.length, 0);
      if (receiptKey != null) receiptKey.fillRange(0, receiptKey.length, 0);
      if (stage != null && await stage.exists()) {
        await stage.delete(recursive: true);
      }
    }
  }

  Future<void> _chooseGoogleDriveBackup() async {
    setState(() {
      _working = true;
      _error = null;
      _status = 'Loading encrypted backups from Google Drive…';
    });
    try {
      final files = await GoogleDriveBackupService().listEncryptedBackups();
      if (!mounted) return;
      setState(() {
        _working = false;
        _status = files.isEmpty
            ? 'No My Money Manager encrypted backups were found in this Google account.'
            : 'Select a backup to download and verify. Your current profile data will not change during verification.';
      });
      if (files.isEmpty) return;
      final selected = await showModalBottomSheet<GoogleDriveBackupFile>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Google Drive backups',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              for (final file in files)
                ListTile(
                  leading: const Icon(Icons.cloud_download_outlined),
                  title: Text(file.fileName),
                  subtitle: Text(
                    '${_formatBytes(file.sizeBytes)}'
                    '${file.createdTime == null ? '' : ' • ${MaterialLocalizations.of(sheetContext).formatMediumDate(file.createdTime!.toLocal())}'}',
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(file),
                ),
            ],
          ),
        ),
      );
      if (selected == null || !mounted) return;
      setState(() {
        _working = true;
        _status = 'Downloading encrypted backup from Google Drive…';
      });
      final bytes = await GoogleDriveBackupService().downloadEncryptedBackup(
        file: selected,
      );
      if (!mounted) return;
      setState(() {
        _working = false;
        _status = 'Download complete. Enter the backup password to verify it.';
      });
      await _inspectBackup(
        remoteBytes: bytes,
        remoteFileName: selected.fileName,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = 'Could not load or download Google Drive backup: $error';
        _status = null;
      });
    }
  }

  Future<void> _commitRestore() async {
    final stage = _verifiedStage;
    final profileId = _verifiedProfileId;
    if (stage == null || profileId == null || !await stage.exists()) {
      setState(() => _error =
          'Verify the backup again. The staged backup is no longer available.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Replace current profile data?'),
        content: const Text(
          'This will replace the selected profile database and encrypted receipt files with the verified backup. A rollback copy and recovery journal will be used. Do not close the app while restore is running.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Restore profile'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final scope = ProfileAccessScope.of(context);
      final fileArtifacts =
          await scope.databaseFactory.inspectRestoreArtifacts();
      if (fileArtifacts.isNotEmpty) {
        final profiles = fileArtifacts
            .map((item) => item.profileId.value)
            .join(', ');
        throw StateError(
          'Interrupted SQLCipher restore files need manual review for profiles: $profiles',
        );
      }
      final temporary = await getTemporaryDirectory();
      await RestoreRecoveryPreflightGuard(
        BackupRestorePendingJournalLookup(
          BackupRestoreCrashRecovery(databaseFactory: scope.databaseFactory),
        ),
      ).ensureNoPendingRecovery(
        stagingRoot: temporary,
        documentsDirectory: await getApplicationDocumentsDirectory(),
      );
    } catch (error) {
      if (mounted)
        setState(() => _error =
            'Restore blocked because a previous recovery item needs review: $error');
      return;
    }

    final masterPassword = await _askBackupPassword(
      title: 'Verify master password again',
      label: 'Master password',
    );
    if (masterPassword == null || !mounted) return;

    setState(() {
      _working = true;
      _error = null;
      _status = 'Rechecking installed keys and staged backup before restore…';
    });

    var committed = false;
    try {
      final scope = ProfileAccessScope.of(context);
      if (!await scope.credentials.verify(masterPassword)) {
        throw StateError('Master password verification failed.');
      }
      final attachmentKeys = EncryptedAttachmentService(profileId: profileId);
      final readiness = ProfileRestoreCommitReadinessCoordinator(
        profileLookup: ProfileRegistryRestoreLookup(scope.registry),
        databaseKeyLookup:
            ProfileDatabaseRestoreKeyLookup(scope.databaseKeyEnvelopes),
        receiptKeyLookup: ProfileReceiptRestoreKeyLookup(attachmentKeys),
        stagedDataVerifier: BackupRestoreStagedDataVerifier(
          BackupRestoreIntegrityVerifier(),
        ),
        commitExecutor: ProfileRestoreExecutionCommitExecutor(
          ProfileRestoreExecutionCoordinator(
            sessionLifecycle:
                DatabaseSessionRestoreLifecycle(scope.databaseSession),
            committer: BackupRestoreCommitterAdapter(
              BackupRestoreCommitCoordinator(
                  databaseFactory: scope.databaseFactory),
            ),
          ),
        ),
      );

      await readiness.verifyAndCommit(
        profileId: profileId,
        stagingDirectory: stage,
        documentsDirectory: await getApplicationDocumentsDirectory(),
        verifiedMasterPassword: masterPassword,
      );
      committed = true;

      // Reopen the restored profile so the app returns to a usable state.
      await scope.databaseSession.openProfile(
        profileId: profileId,
        masterPassword: masterPassword,
      );

      if (await stage.exists()) await stage.delete(recursive: true);
      _verifiedStage = null;
      _verifiedProfileId = null;
      if (!mounted) return;
      setState(() {
        _working = false;
        _status =
            'Restore committed and the profile database reopened successfully.';
        _entries = const [];
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = committed
            ? 'Restore was committed, but reopening the profile failed: $error. Reopen the profile from the Profiles screen.'
            : 'Restore was not committed: $error';
      });
    }
  }

  @override
  void dispose() {
    final stage = _verifiedStage;
    if (stage != null) {
      // Best-effort cleanup when leaving the screen.
      stage.exists().then((exists) {
        if (exists) stage.delete(recursive: true);
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeProfile =
        ProfileAccessScope.of(context).databaseSession.activeProfileId?.value;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Restore profile backup')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.restore_outlined, size: 52),
          const SizedBox(height: 12),
          Text('Verify encrypted backup',
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
              textAlign: TextAlign.center),
          const SizedBox(height: 8),
          const Text(
              'Select a .mmbak file and enter its backup password. This step authenticates and inspects the backup only. It does not replace your current database or receipts.',
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Card(
              child: ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: const Text('Target profile'),
                  subtitle:
                      Text(activeProfile ?? 'No profile is currently open'))),
          if (_fileName != null)
            Card(
                child: ListTile(
                    leading: const Icon(Icons.insert_drive_file_outlined),
                    title: const Text('Selected backup'),
                    subtitle: Text(_fileName!))),
          if (_error != null)
            Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                    padding: const EdgeInsets.all(14), child: Text(_error!))),
          if (_status != null)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(14), child: Text(_status!))),
          if (_entries.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Backup contents',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            for (final entry in _entries)
              ListTile(
                  dense: true,
                  leading: const Icon(Icons.description_outlined),
                  title: Text(entry.key),
                  trailing: Text(_formatBytes(entry.value))),
          ],
          if (_working)
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: LinearProgressIndicator()),
          const SizedBox(height: 16),
          FilledButton.icon(
              onPressed:
                  _working || activeProfile == null ? null : _inspectBackup,
              icon: const Icon(Icons.verified_user_outlined),
              label: const Text('Select and verify backup')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _working || activeProfile == null
                ? null
                : _chooseGoogleDriveBackup,
            icon: const Icon(Icons.cloud_download_outlined),
            label: const Text('Restore from Google Drive'),
          ),
          const SizedBox(height: 12),
          if (_verifiedStage != null)
            FilledButton.icon(
              onPressed: _working ? null : _commitRestore,
              icon: const Icon(Icons.restore),
              label: const Text('Restore verified backup'),
            ),
          const Text(
              'Restore requires a second master-password check and explicit confirmation. Pending or invalid restore journals block a new restore until reviewed. Registry and secure-storage key envelopes are not replaced by this action.',
              style: TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}
