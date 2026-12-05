import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/backup/profile_backup_export_coordinator.dart';
import '../../../core/backup/google_drive_backup_service.dart';
import '../../../core/backup/backup_reminder_service.dart';
import '../../../core/profiles/profile_id.dart';
import '../../../core/profiles/encrypted_file_profile_registry_store.dart';
import '../../../core/security/flutter_secure_registry_key_provider.dart';
import '../../../core/profiles/profile_access_scope.dart';
import '../../finance/data/encrypted_attachment_service.dart';

class ProfileBackupExportScreen extends StatefulWidget {
  const ProfileBackupExportScreen({super.key});

  @override
  State<ProfileBackupExportScreen> createState() =>
      _ProfileBackupExportScreenState();
}

class _ProfileBackupExportScreenState extends State<ProfileBackupExportScreen> {
  bool _working = false;
  String? _error;
  String? _status;

  Future<String?> _askPassword({
    required String title,
    required String label,
    required bool requireTwelveCharacters,
  }) async {
    final controller = TextEditingController();
    var obscure = true;
    final value = await showDialog<String>(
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
              helperText:
                  requireTwelveCharacters ? 'At least 12 characters' : null,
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
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (value == null || value.isEmpty) return null;
    if (requireTwelveCharacters && value.runes.length < 12) {
      _showError('Backup password must contain at least 12 characters.');
      return null;
    }
    return value;
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _status = null;
    });
  }

  Future<void> _configureBackupReminder() async {
    final profileId =
        ProfileAccessScope.of(context).databaseSession.activeProfileId?.value;
    if (profileId == null) {
      _showError('Open a profile before setting a backup reminder.');
      return;
    }

    var cadence = BackupReminderCadence.weekly;
    var selectedTime = const TimeOfDay(hour: 18, minute: 0);
    try {
      final existing = await BackupReminderService().readConfig(profileId);
      if (existing != null) {
        cadence = existing['cadence'] == 'monthly'
            ? BackupReminderCadence.monthly
            : BackupReminderCadence.weekly;
        selectedTime = TimeOfDay(
          hour: (existing['hour'] as num?)?.toInt() ?? 18,
          minute: (existing['minute'] as num?)?.toInt() ?? 0,
        );
      }
    } catch (error) {
      _showError('Could not read backup reminder settings: $error');
      return;
    }
    if (!mounted) return;

    final result = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Backup reminder'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                  'Choose when the app should remind you to create an encrypted backup.'),
              const SizedBox(height: 16),
              DropdownButtonFormField<BackupReminderCadence>(
                value: cadence,
                decoration: const InputDecoration(labelText: 'Frequency'),
                items: const [
                  DropdownMenuItem(
                    value: BackupReminderCadence.weekly,
                    child: Text('Every week'),
                  ),
                  DropdownMenuItem(
                    value: BackupReminderCadence.monthly,
                    child: Text('Every month'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => cadence = value);
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showTimePicker(
                    context: dialogContext,
                    initialTime: selectedTime,
                  );
                  if (picked != null) {
                    setDialogState(() => selectedTime = picked);
                  }
                },
                icon: const Icon(Icons.schedule),
                label: Text(
                    'Reminder time: ${selectedTime.format(dialogContext)}'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop({
                'cadence': cadence,
                'hour': selectedTime.hour,
                'minute': selectedTime.minute,
              }),
              child: const Text('Save reminder'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;

    setState(() {
      _working = true;
      _error = null;
      _status = 'Setting up backup reminders…';
    });
    try {
      await BackupReminderService().configure(
        profileId: profileId,
        cadence: result['cadence'] as BackupReminderCadence,
        hour: result['hour'] as int,
        minute: result['minute'] as int,
      );
      if (!mounted) return;
      setState(() {
        _working = false;
        _status =
            'Backup reminder saved. The app will remind you to create a backup. It will not upload automatically.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = 'Could not set backup reminder: $error';
        _status = null;
      });
    }
  }

  Future<void> _cancelBackupReminder() async {
    final profileId =
        ProfileAccessScope.of(context).databaseSession.activeProfileId?.value;
    if (profileId == null) return;
    setState(() {
      _working = true;
      _error = null;
      _status = 'Cancelling backup reminders…';
    });
    try {
      await BackupReminderService().cancel(profileId);
      if (!mounted) return;
      setState(() {
        _working = false;
        _status = 'Backup reminders cancelled.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = 'Could not cancel backup reminders: $error';
        _status = null;
      });
    }
  }

  Future<void> _export({bool uploadToGoogleDrive = false}) async {
    final scope = ProfileAccessScope.of(context);
    final profileIdValue = scope.databaseSession.activeProfileId?.value;
    final activeDatabase = scope.databaseSession.activeDatabaseHandle;
    if (profileIdValue == null || activeDatabase == null) {
      _showError('Open a profile before exporting its backup.');
      return;
    }
    final profileId = ProfileId(profileIdValue);

    final masterPassword = await _askPassword(
      title: 'Verify master password',
      label: 'Master password',
      requireTwelveCharacters: false,
    );
    if (masterPassword == null || !mounted) return;

    final backupPassword = await _askPassword(
      title: 'Set backup password',
      label: 'New backup password',
      requireTwelveCharacters: true,
    );
    if (backupPassword == null || !mounted) return;
    final confirmedBackupPassword = await _askPassword(
      title: 'Confirm backup password',
      label: 'Re-enter backup password',
      requireTwelveCharacters: true,
    );
    if (confirmedBackupPassword == null || !mounted) return;
    if (backupPassword != confirmedBackupPassword) {
      _showError(
          'Backup passwords do not match. Start again and enter them carefully.');
      return;
    }

    setState(() {
      _working = true;
      _error = null;
      _status = 'Verifying credentials and preparing profile data…';
    });

    var databaseClosed = false;
    try {
      if (!await scope.credentials.verify(masterPassword)) {
        throw StateError('Master password verification failed.');
      }

      final referenceRows = await activeDatabase.query(
        'transaction_attachments',
        columns: ['encrypted_relative_path'],
      );
      final referencedPaths = referenceRows
          .map((row) => row['encrypted_relative_path'] as String)
          .toList(growable: false);

      final attachmentService = EncryptedAttachmentService(
        profileId: profileId,
        database: activeDatabase,
      );

      final coordinator = ProfileBackupExportCoordinator(
        exportClosedDatabase: ({
          required ProfileId profileId,
          required String destinationPath,
        }) async {
          await scope.databaseSession.closeAll();
          databaseClosed = true;
          await scope.databaseFactory.exportClosedEncryptedDatabase(
            profileId: profileId,
            destinationPath: destinationPath,
          );
        },
        databaseKeyEnvelopeStore: scope.databaseKeyEnvelopeStore,
        exportPortableDatabaseKeyEnvelope: ({
          required ProfileId profileId,
          required String verifiedMasterPassword,
        }) async {
          if (profileId.value != profileIdValue) {
            throw StateError('Profile changed during backup export.');
          }
          return scope.databaseKeyEnvelopes.exportPortableDatabaseKeyEnvelope(
            profileId: profileId,
            verifiedMasterPassword: verifiedMasterPassword,
          );
        },
        listReferencedReceiptPaths: ({
          required ProfileId profileId,
        }) async =>
            referencedPaths,
        exportPortableReceiptKeyEnvelope: ({
          required ProfileId profileId,
          required String verifiedMasterPassword,
        }) async {
          if (profileId.value != profileIdValue) {
            throw StateError('Profile changed during backup export.');
          }
          return attachmentService.exportPortableKeyEnvelope(
            verifiedMasterPassword: verifiedMasterPassword,
          );
        },
        exportRegistryRecoveryEnvelope:
            scope.registryRecoveryManager.exportRecoveryEnvelope,
        exportProfileRegistrySnapshot: ({
          required ProfileId profileId,
        }) async {
          if (profileId.value != profileIdValue) {
            throw StateError('Profile changed during backup export.');
          }
          final registryStore = EncryptedFileProfileRegistryStore(
            keyProvider: FlutterSecureRegistryKeyProvider(),
          );
          return registryStore.exportProfileEncryptedSnapshot(profileId.value);
        },
      );

      final documents = await getApplicationDocumentsDirectory();
      final temporary = await getTemporaryDirectory();
      if (!mounted) return;
      setState(() => _status = 'Encrypting backup…');
      final backupBytes = await coordinator.createBackup(
        profileId: profileId,
        password: backupPassword,
        verifiedMasterPassword: masterPassword,
        documentsDirectory: documents,
        temporaryRoot: temporary,
      );

      if (databaseClosed) {
        await scope.databaseSession.openProfile(
          profileId: profileId,
          masterPassword: masterPassword,
        );
        databaseClosed = false;
      }

      if (!mounted) return;
      final stamp = DateTime.now()
          .toUtc()
          .toIso8601String()
          .replaceAll(':', '-')
          .replaceAll('.', '-');
      final fileName = 'my_money_manager_${profileId.value}_$stamp.mmbak';

      if (uploadToGoogleDrive) {
        setState(() => _status =
            'Connecting to Google Drive and uploading encrypted backup…');
        final receipt = await GoogleDriveBackupService().uploadEncryptedBackup(
          bytes: backupBytes,
          fileName: fileName,
        );
        if (!mounted) return;
        setState(() {
          _working = false;
          _error = null;
          _status =
              'Encrypted backup uploaded to Google Drive. File: ${receipt.fileName} (${receipt.sizeBytes} bytes).';
        });
      } else {
        setState(() => _status = 'Choose where to save the encrypted backup…');
        final savedPath = await FilePicker.platform.saveFile(
          dialogTitle: 'Save encrypted profile backup',
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: const ['mmbak'],
          bytes: backupBytes,
        );
        if (!mounted) return;
        if (savedPath == null) {
          setState(() {
            _working = false;
            _status =
                'Backup was created, but saving was cancelled. No file was saved.';
          });
          return;
        }
        setState(() {
          _working = false;
          _error = null;
          _status = 'Encrypted backup saved successfully.';
        });
      }
    } catch (caughtError) {
      var error = caughtError;
      if (databaseClosed) {
        try {
          await scope.databaseSession.openProfile(
            profileId: profileId,
            masterPassword: masterPassword,
          );
        } catch (reopenError) {
          error = StateError(
              '$error. Profile database could not be reopened: $reopenError');
        }
      }
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = 'Backup export failed: $error';
        _status = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeProfileId =
        ProfileAccessScope.of(context).databaseSession.activeProfileId?.value;
    return Scaffold(
      appBar: AppBar(title: const Text('Export profile backup')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.lock_person_outlined, size: 52),
          const SizedBox(height: 12),
          Text(
            'Encrypted profile backup',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(
            'The backup includes the encrypted database, profile receipts, '
            'key envelopes and registry recovery envelope. A separate backup '
            'password is required to open this file later.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: const Text('Selected profile'),
              subtitle: Text(activeProfileId ?? 'No profile is currently open'),
            ),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(_error!),
              ),
            ),
          if (_status != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(_status!),
              ),
            ),
          if (_working) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _working || activeProfileId == null ? null : _export,
            icon: const Icon(Icons.save_alt),
            label: const Text('Create encrypted backup'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _working || activeProfileId == null
                ? null
                : () => _export(uploadToGoogleDrive: true),
            icon: const Icon(Icons.cloud_upload_outlined),
            label: const Text('Back up to Google Drive'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _working || activeProfileId == null
                ? null
                : _configureBackupReminder,
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('Schedule backup reminder'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _working || activeProfileId == null
                ? null
                : _cancelBackupReminder,
            icon: const Icon(Icons.notifications_off_outlined),
            label: const Text('Cancel backup reminders'),
          ),
          const SizedBox(height: 8),
          const Text(
            'Google Drive stores the encrypted .mmbak file. Google cannot read your profile data from this backup. You will still need the backup password to restore it. Backup reminders only notify you. They do not create or upload backups automatically.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 12),
          const Text(
            'Keep the backup password safe. It cannot be recovered if you forget it.',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
