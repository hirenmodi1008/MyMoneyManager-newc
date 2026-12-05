import 'dart:io';

import '../profiles/profile_id.dart';
import '../profiles/profile_registry.dart';
import '../security/profile_key_envelope_service.dart';
import '../../features/finance/data/encrypted_attachment_service.dart';
import 'backup_restore_integrity_verifier.dart';
import 'profile_restore_execution_coordinator.dart';

abstract interface class RestoreProfileLookup {
  Future<int> countProfile(ProfileId profileId);
}

abstract interface class RestoreDatabaseKeyLookup {
  Future<bool> hasKey(ProfileId profileId);
  Future<List<int>> unwrapKey({
    required ProfileId profileId,
    required String verifiedMasterPassword,
  });
}

abstract interface class RestoreReceiptKeyLookup {
  Future<List<int>> readKey(ProfileId profileId);
}

abstract interface class RestoreStagedDataVerifier {
  Future<BackupRestoreIntegrityReport> verify({
    required Directory stagingDirectory,
    required ProfileId profileId,
    required List<int> databaseKey,
    required List<int> receiptKey,
  });
}

abstract interface class RestoreCommitExecutor {
  Future<void> execute({
    required ProfileId profileId,
    required Directory stagingDirectory,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required BackupRestoreIntegrityReport verifiedReport,
  });
}

class ProfileRegistryRestoreLookup implements RestoreProfileLookup {
  ProfileRegistryRestoreLookup(this.registry);
  final ProfileRegistry registry;

  @override
  Future<int> countProfile(ProfileId profileId) async {
    final profiles = await registry.listProfiles(includeArchived: true);
    return profiles.where((profile) => profile.id == profileId.value).length;
  }
}

class ProfileDatabaseRestoreKeyLookup implements RestoreDatabaseKeyLookup {
  ProfileDatabaseRestoreKeyLookup(this.envelopes);
  final ProfileKeyEnvelopeService envelopes;

  @override
  Future<bool> hasKey(ProfileId profileId) => envelopes.contains(profileId);

  @override
  Future<List<int>> unwrapKey({
    required ProfileId profileId,
    required String verifiedMasterPassword,
  }) =>
      envelopes.unwrapDatabaseKey(
        profileId: profileId,
        verifiedMasterPassword: verifiedMasterPassword,
      );
}

class ProfileReceiptRestoreKeyLookup implements RestoreReceiptKeyLookup {
  ProfileReceiptRestoreKeyLookup(this.attachments);
  final EncryptedAttachmentService attachments;

  @override
  Future<List<int>> readKey(ProfileId profileId) async {
    if (attachments.profileId != profileId) {
      throw StateError('Receipt key service belongs to a different profile.');
    }
    return attachments.readStoredKeyForRestore();
  }
}

class BackupRestoreStagedDataVerifier implements RestoreStagedDataVerifier {
  BackupRestoreStagedDataVerifier(this.verifier);
  final BackupRestoreIntegrityVerifier verifier;

  @override
  Future<BackupRestoreIntegrityReport> verify({
    required Directory stagingDirectory,
    required ProfileId profileId,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) =>
      verifier.verify(
        stagingDirectory: stagingDirectory,
        expectedProfileId: profileId,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      );
}

class ProfileRestoreExecutionCommitExecutor implements RestoreCommitExecutor {
  ProfileRestoreExecutionCommitExecutor(this.coordinator);
  final ProfileRestoreExecutionCoordinator coordinator;

  @override
  Future<void> execute({
    required ProfileId profileId,
    required Directory stagingDirectory,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required BackupRestoreIntegrityReport verifiedReport,
  }) =>
      coordinator.execute(
        profileId: profileId,
        stagingDirectory: stagingDirectory,
        documentsDirectory: documentsDirectory,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
        verifiedReport: verifiedReport,
      );
}

/// Runs the final new-device restore sequence after the profile registry and
/// portable key envelopes have been installed:
/// registry check -> database-key unwrap -> receipt-key read -> staged-data
/// cryptographic verification -> session shutdown and restore commit.
///
/// This coordinator does not install registry snapshots or key envelopes.
/// Those remain separate first-time installation steps and must complete first.
class ProfileRestoreCommitReadinessCoordinator {
  ProfileRestoreCommitReadinessCoordinator({
    required RestoreProfileLookup profileLookup,
    required RestoreDatabaseKeyLookup databaseKeyLookup,
    required RestoreReceiptKeyLookup receiptKeyLookup,
    required RestoreStagedDataVerifier stagedDataVerifier,
    required RestoreCommitExecutor commitExecutor,
  })  : _profileLookup = profileLookup,
        _databaseKeyLookup = databaseKeyLookup,
        _receiptKeyLookup = receiptKeyLookup,
        _stagedDataVerifier = stagedDataVerifier,
        _commitExecutor = commitExecutor;

  final RestoreProfileLookup _profileLookup;
  final RestoreDatabaseKeyLookup _databaseKeyLookup;
  final RestoreReceiptKeyLookup _receiptKeyLookup;
  final RestoreStagedDataVerifier _stagedDataVerifier;
  final RestoreCommitExecutor _commitExecutor;

  Future<BackupRestoreIntegrityReport> verifyAndCommit({
    required ProfileId profileId,
    required Directory stagingDirectory,
    required Directory documentsDirectory,
    required String verifiedMasterPassword,
  }) async {
    if (verifiedMasterPassword.isEmpty) {
      throw ArgumentError('A verified master password is required.');
    }
    final profileCount = await _profileLookup.countProfile(profileId);
    if (profileCount != 1) {
      throw StateError(
          'Target profile must exist exactly once in the local registry.');
    }
    if (!await _databaseKeyLookup.hasKey(profileId)) {
      throw StateError('The target profile database key is not installed.');
    }

    final databaseKey = List<int>.from(await _databaseKeyLookup.unwrapKey(
      profileId: profileId,
      verifiedMasterPassword: verifiedMasterPassword,
    ));
    List<int>? receiptKey;
    try {
      if (databaseKey.length != 32) {
        throw StateError('The unwrapped database key is not 256 bits.');
      }
      receiptKey = List<int>.from(await _receiptKeyLookup.readKey(profileId));
      if (receiptKey.length != 32) {
        throw StateError('The installed receipt key is not 256 bits.');
      }

      final report = await _stagedDataVerifier.verify(
        stagingDirectory: stagingDirectory,
        profileId: profileId,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      );
      if (report.profileId != profileId ||
          report.attachmentCount != report.verifiedAttachmentCount) {
        throw StateError(
            'Staged backup verification is incomplete for the target profile.');
      }

      await _commitExecutor.execute(
        profileId: profileId,
        stagingDirectory: stagingDirectory,
        documentsDirectory: documentsDirectory,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
        verifiedReport: report,
      );
      return report;
    } finally {
      databaseKey.fillRange(0, databaseKey.length, 0);
      receiptKey?.fillRange(0, receiptKey.length, 0);
    }
  }
}
