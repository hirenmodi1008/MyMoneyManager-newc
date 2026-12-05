import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';
import '../security/profile_key_envelope_service.dart';
import 'backup_payload_archive.dart';
import 'password_protected_backup_service.dart';

typedef ClosedDatabaseExport = Future<void> Function({
  required ProfileId profileId,
  required String destinationPath,
});

typedef ProfileReceiptReferenceLister = Future<List<String>> Function({
  required ProfileId profileId,
});

typedef PortableReceiptKeyEnvelopeExport = Future<String> Function({
  required ProfileId profileId,
  required String verifiedMasterPassword,
});

typedef RegistryRecoveryEnvelopeExport = Future<List<int>> Function();
typedef ProfileRegistrySnapshotExport = Future<List<int>> Function({
  required ProfileId profileId,
});
typedef PortableDatabaseKeyEnvelopeExport = Future<String> Function({
  required ProfileId profileId,
  required String verifiedMasterPassword,
});

/// Assembles and password-protects a complete profile backup.
///
/// Database-backed callbacks (receipt-reference listing and portable
/// receipt-key export) run before the encrypted database file is exported.
/// The injected database export operation must close the profile session and
/// enforce the closed-database requirement (for example,
/// SqlCipherProfileDatabaseFactory.exportClosedEncryptedDatabase).
/// The receipt-key callback must return the portable, master-password-wrapped
/// receipt-key envelope for this profile.
class ProfileBackupExportCoordinator {
  ProfileBackupExportCoordinator({
    required ClosedDatabaseExport exportClosedDatabase,
    required ProfileKeyEnvelopeStore databaseKeyEnvelopeStore,
    PortableDatabaseKeyEnvelopeExport? exportPortableDatabaseKeyEnvelope,
    required ProfileReceiptReferenceLister listReferencedReceiptPaths,
    required PortableReceiptKeyEnvelopeExport exportPortableReceiptKeyEnvelope,
    required RegistryRecoveryEnvelopeExport exportRegistryRecoveryEnvelope,
    required ProfileRegistrySnapshotExport exportProfileRegistrySnapshot,
    BackupPayloadArchive? archive,
    PasswordProtectedBackupService? passwordBackup,
  })  : _exportClosedDatabase = exportClosedDatabase,
        _databaseKeyEnvelopeStore = databaseKeyEnvelopeStore,
        _exportPortableDatabaseKeyEnvelope = exportPortableDatabaseKeyEnvelope,
        _listReferencedReceiptPaths = listReferencedReceiptPaths,
        _exportPortableReceiptKeyEnvelope = exportPortableReceiptKeyEnvelope,
        _exportRegistryRecoveryEnvelope = exportRegistryRecoveryEnvelope,
        _exportProfileRegistrySnapshot = exportProfileRegistrySnapshot,
        _archive = archive ?? BackupPayloadArchive(),
        _passwordBackup = passwordBackup ?? PasswordProtectedBackupService();

  final ClosedDatabaseExport _exportClosedDatabase;
  final ProfileKeyEnvelopeStore _databaseKeyEnvelopeStore;
  final PortableDatabaseKeyEnvelopeExport? _exportPortableDatabaseKeyEnvelope;
  final ProfileReceiptReferenceLister _listReferencedReceiptPaths;
  final PortableReceiptKeyEnvelopeExport _exportPortableReceiptKeyEnvelope;
  final RegistryRecoveryEnvelopeExport _exportRegistryRecoveryEnvelope;
  final ProfileRegistrySnapshotExport _exportProfileRegistrySnapshot;
  final BackupPayloadArchive _archive;
  final PasswordProtectedBackupService _passwordBackup;

  /// Returns a password-protected backup byte stream.
  ///
  /// [documentsDirectory] is the app documents directory containing
  /// `private_receipts/<profileId>`. [temporaryRoot] must be app-private.
  /// No backup is written to an external destination by this method.
  Future<Uint8List> createBackup({
    required ProfileId profileId,
    required String password,
    required String verifiedMasterPassword,
    required Directory documentsDirectory,
    required Directory temporaryRoot,
  }) async {
    _validateProfileId(profileId);
    if (verifiedMasterPassword.isEmpty) {
      throw ArgumentError('A verified master password is required.');
    }

    // Query references while the profile database session is still available.
    final referencedReceiptPaths = await _listReferencedReceiptPaths(
      profileId: profileId,
    );
    final databaseEnvelope = _exportPortableDatabaseKeyEnvelope == null
        ? await _databaseKeyEnvelopeStore.read(profileId)
        : await _exportPortableDatabaseKeyEnvelope(
            profileId: profileId,
            verifiedMasterPassword: verifiedMasterPassword,
          );
    if (databaseEnvelope == null || databaseEnvelope.isEmpty) {
      throw StateError('Profile database key envelope is missing.');
    }

    final receiptEnvelope = await _exportPortableReceiptKeyEnvelope(
      profileId: profileId,
      verifiedMasterPassword: verifiedMasterPassword,
    );
    if (receiptEnvelope.trim().isEmpty) {
      throw StateError('Portable receipt-key envelope is missing.');
    }

    final recoveryEnvelope = await _exportRegistryRecoveryEnvelope();
    if (recoveryEnvelope.isEmpty) {
      throw StateError('Registry recovery envelope is empty.');
    }
    final profileRegistrySnapshot = await _exportProfileRegistrySnapshot(
      profileId: profileId,
    );
    if (profileRegistrySnapshot.isEmpty) {
      throw StateError('Encrypted profile registry snapshot is empty.');
    }

    final receiptRoot = Directory(p.join(
      documentsDirectory.path,
      'private_receipts',
      profileId.value,
    ));
    final work = await temporaryRoot.createTemp(
      'mmm_backup_${profileId.value}_',
    );
    try {
      final databaseFile = File(p.join(work.path, 'profile.db'));
      await _exportClosedDatabase(
        profileId: profileId,
        destinationPath: databaseFile.path,
      );
      if (!await databaseFile.exists() || await databaseFile.length() == 0) {
        throw StateError(
            'Encrypted profile database export is missing or empty.');
      }

      final entries = <String, List<int>>{
        'profile_manifest.json': utf8.encode(jsonEncode({
          'v': 1,
          'profile_id': profileId.value,
          'database_entry': 'profile.db',
        })),
        'profile.db': await databaseFile.readAsBytes(),
        'keys/database-key.envelope': utf8.encode(databaseEnvelope),
        'keys/receipt-key.portable-envelope': utf8.encode(receiptEnvelope),
        'recovery/registry-recovery.envelope': recoveryEnvelope,
        'registry/profile.snapshot': profileRegistrySnapshot,
      };

      final collectedReceiptPaths = await _collectReceiptFiles(
        receiptRoot: receiptRoot,
        profileId: profileId,
        entries: entries,
      );
      for (final referencedPath in referencedReceiptPaths) {
        final normalizedReference =
            _validateReferencedReceiptPath(referencedPath, profileId);
        if (!collectedReceiptPaths.contains(normalizedReference)) {
          throw StateError(
            'A database-referenced receipt is missing from the profile receipt directory.',
          );
        }
      }

      final payload = _archive.encode(entries);
      return await _passwordBackup.seal(
        profileId: profileId,
        password: password,
        payload: payload,
      );
    } finally {
      if (await work.exists()) {
        await work.delete(recursive: true);
      }
    }
  }

  Future<Set<String>> _collectReceiptFiles({
    required Directory receiptRoot,
    required ProfileId profileId,
    required Map<String, List<int>> entries,
  }) async {
    if (!await receiptRoot.exists()) return <String>{};

    final rootType = await FileSystemEntity.type(
      receiptRoot.path,
      followLinks: false,
    );
    if (rootType != FileSystemEntityType.directory) {
      throw StateError('Profile receipt root is not a regular directory.');
    }

    final collected = <String>{};
    await for (final entity in receiptRoot.list(
      recursive: true,
      followLinks: false,
    )) {
      final type = await FileSystemEntity.type(
        entity.path,
        followLinks: false,
      );
      if (type == FileSystemEntityType.link) {
        throw StateError('Symbolic links are not allowed in profile receipts.');
      }
      if (type == FileSystemEntityType.directory) continue;
      if (type != FileSystemEntityType.file) {
        throw StateError('Unsupported filesystem entry in profile receipts.');
      }

      final relative = p.relative(entity.path, from: receiptRoot.path);
      final normalized = relative.split(p.separator).join('/');
      final archiveName = 'private_receipts/${profileId.value}/$normalized';
      final bytes = await File(entity.path).readAsBytes();
      if (bytes.isEmpty) {
        throw StateError('An encrypted receipt file is empty.');
      }
      if (entries.containsKey(archiveName)) {
        throw StateError('Duplicate receipt path encountered during backup.');
      }
      entries[archiveName] = bytes;
      collected.add(archiveName);
    }
    return collected;
  }

  void _validateProfileId(ProfileId profileId) {
    final value = profileId.value;
    if (value.isEmpty ||
        value == '.' ||
        value == '..' ||
        p.isAbsolute(value) ||
        value.contains('/') ||
        value.contains(r'\\') ||
        value.contains(':')) {
      throw ArgumentError('Profile ID is not safe for backup paths.');
    }
  }

  String _validateReferencedReceiptPath(String value, ProfileId profileId) {
    final normalized = value.replaceAll(r'\\', '/');
    final prefix = 'private_receipts/${profileId.value}/';
    if (!normalized.startsWith(prefix) ||
        normalized.split('/').any(
              (part) => part.isEmpty || part == '.' || part == '..',
            )) {
      throw StateError(
          'Database contains an unsafe or cross-profile receipt path.');
    }
    return normalized;
  }
}
