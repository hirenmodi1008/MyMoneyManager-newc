import 'dart:io';

import '../profiles/profile_id.dart';
import '../security/profile_database_session_controller.dart';
import 'backup_restore_commit_coordinator.dart';
import 'backup_restore_integrity_verifier.dart';

/// Minimal lifecycle contract used to guarantee that no profile database
/// handle remains open while the restore commit replaces its encrypted file.
abstract interface class RestoreSessionLifecycle {
  Future<void> closeAll();
  List<ProfileId> get openProfileIds;
}

/// Commit contract makes the execution boundary independently testable.
abstract interface class ProfileRestoreCommitter {
  Future<void> commit({
    required ProfileId profileId,
    required Directory stagingDirectory,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required BackupRestoreIntegrityReport verifiedReport,
  });
}

class DatabaseSessionRestoreLifecycle implements RestoreSessionLifecycle {
  DatabaseSessionRestoreLifecycle(this.sessionController);

  final ProfileDatabaseSessionController sessionController;

  @override
  Future<void> closeAll() => sessionController.closeAll();

  @override
  List<ProfileId> get openProfileIds => sessionController.openProfileIds;
}

class BackupRestoreCommitterAdapter implements ProfileRestoreCommitter {
  BackupRestoreCommitterAdapter(this.coordinator);

  final BackupRestoreCommitCoordinator coordinator;

  @override
  Future<void> commit({
    required ProfileId profileId,
    required Directory stagingDirectory,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required BackupRestoreIntegrityReport verifiedReport,
  }) {
    return coordinator.commit(
      profileId: profileId,
      stagingDirectory: stagingDirectory,
      documentsDirectory: documentsDirectory,
      databaseKey: databaseKey,
      receiptKey: receiptKey,
      verifiedReport: verifiedReport,
    );
  }
}

/// Enforces session shutdown before the destructive database/receipt commit.
///
/// This does not install registry or secure-storage key envelopes. Those must
/// already be installed and authenticated by their dedicated installation
/// services before this execution step is called.
class ProfileRestoreExecutionCoordinator {
  ProfileRestoreExecutionCoordinator({
    required RestoreSessionLifecycle sessionLifecycle,
    required ProfileRestoreCommitter committer,
  })  : _sessionLifecycle = sessionLifecycle,
        _committer = committer;

  final RestoreSessionLifecycle _sessionLifecycle;
  final ProfileRestoreCommitter _committer;

  Future<void> execute({
    required ProfileId profileId,
    required Directory stagingDirectory,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required BackupRestoreIntegrityReport verifiedReport,
  }) async {
    if (verifiedReport.profileId != profileId ||
        databaseKey.length != 32 ||
        receiptKey.length != 32 ||
        verifiedReport.attachmentCount !=
            verifiedReport.verifiedAttachmentCount) {
      throw StateError(
          'Restore inputs are not fully verified for the target profile.');
    }

    final transientDatabaseKey = List<int>.from(databaseKey);
    final transientReceiptKey = List<int>.from(receiptKey);
    try {
      await _sessionLifecycle.closeAll();
      if (_sessionLifecycle.openProfileIds.isNotEmpty) {
        throw StateError(
          'Restore is blocked because one or more profile database sessions remain open.',
        );
      }

      await _committer.commit(
        profileId: profileId,
        stagingDirectory: stagingDirectory,
        documentsDirectory: documentsDirectory,
        databaseKey: transientDatabaseKey,
        receiptKey: transientReceiptKey,
        verifiedReport: verifiedReport,
      );
    } finally {
      transientDatabaseKey.fillRange(0, transientDatabaseKey.length, 0);
      transientReceiptKey.fillRange(0, transientReceiptKey.length, 0);
    }
  }
}
