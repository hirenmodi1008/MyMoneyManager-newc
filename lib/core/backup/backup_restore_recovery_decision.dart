import 'dart:io';

import 'package:path/path.dart' as p;

import 'backup_restore_crash_recovery.dart';

enum RestoreRecoveryChoice {
  keepCurrentGeneration,
  restorePreviousGeneration,
}

enum RestoreRecoveryReadiness {
  readyForExplicitAction,
  blockedMissingRollbackArtifact,
  blockedInvalidJournal,
  blockedInconsistentArtifacts,
}

class RestoreRecoveryDecision {
  const RestoreRecoveryDecision({
    required this.choice,
    required this.readiness,
    required this.profileId,
    required this.summary,
    required this.databaseSourcePath,
    required this.receiptSourcePath,
    required this.journalPath,
  });

  final RestoreRecoveryChoice choice;
  final RestoreRecoveryReadiness readiness;
  final String profileId;
  final String summary;
  final String? databaseSourcePath;
  final String? receiptSourcePath;
  final String? journalPath;

  bool get canProceed =>
      readiness == RestoreRecoveryReadiness.readyForExplicitAction;
}

/// Produces a preflight decision only. It never changes, deletes, or renames
/// financial data. The UI must ask the user to explicitly select an action,
/// then a separately reviewed recovery executor must re-verify keys and data.
class RestoreRecoveryDecisionPlanner {
  Future<RestoreRecoveryDecision> plan({
    required RestoreRecoveryItem item,
    required RestoreRecoveryChoice choice,
    required Directory stagingRoot,
    required Directory documentsDirectory,
  }) async {
    if (item.status == RestoreRecoveryStatus.journalInvalid ||
        item.journalPath == null ||
        item.profileId.value == 'unknown') {
      return _blocked(
          item,
          choice,
          RestoreRecoveryReadiness.blockedInvalidJournal,
          'The journal is invalid or incomplete. Preserve every artifact and require manual support.');
    }

    final journalFile = File(item.journalPath!);
    if (!await journalFile.exists()) {
      return _blocked(
          item,
          choice,
          RestoreRecoveryReadiness.blockedInconsistentArtifacts,
          'The journal disappeared after inspection. Re-scan before any recovery action.');
    }

    final dbRollback = File(item.rollbackDatabasePath ??
        p.join(
            stagingRoot.path, 'previous_profile_${item.profileId.value}.db'));
    final liveReceipts = Directory(p.join(
      documentsDirectory.path,
      'private_receipts',
      item.profileId.value,
    ));

    if (choice == RestoreRecoveryChoice.keepCurrentGeneration) {
      // This option is not equivalent to "delete rollback". Keeping current
      // means preserve all files and request a fresh integrity verification.
      if (!item.databaseExists || !item.liveReceiptDirectoryExists) {
        return _blocked(
            item,
            choice,
            RestoreRecoveryReadiness.blockedInconsistentArtifacts,
            'The current database or receipt directory is missing. Keeping current data cannot be approved from file presence alone.');
      }
      return RestoreRecoveryDecision(
        choice: choice,
        readiness: RestoreRecoveryReadiness.readyForExplicitAction,
        profileId: item.profileId.value,
        summary:
            'Current files are present. Re-verify the live database with its SQLCipher key and all referenced receipts with the receipt key. Keep the journal and rollback artifacts until verification passes.',
        databaseSourcePath: null,
        receiptSourcePath: liveReceipts.path,
        journalPath: item.journalPath,
      );
    }

    if (!item.databaseRollbackExists || !item.receiptRollbackExists) {
      return _blocked(
          item,
          choice,
          RestoreRecoveryReadiness.blockedMissingRollbackArtifact,
          'The previous database and/or receipt rollback artifact is missing. Previous-generation restore is blocked.');
    }
    if (!await dbRollback.exists()) {
      return _blocked(
          item,
          choice,
          RestoreRecoveryReadiness.blockedMissingRollbackArtifact,
          'The previous database rollback file is no longer present.');
    }

    final rollbackReceiptPath = item.rollbackReceiptsPath;
    if (rollbackReceiptPath == null ||
        !await Directory(rollbackReceiptPath).exists()) {
      return _blocked(
          item,
          choice,
          RestoreRecoveryReadiness.blockedMissingRollbackArtifact,
          'The previous receipt directory cannot be located safely.');
    }

    return RestoreRecoveryDecision(
      choice: choice,
      readiness: RestoreRecoveryReadiness.readyForExplicitAction,
      profileId: item.profileId.value,
      summary:
          'Previous-generation artifacts are present. Before restoring, authenticate the rollback database with this profile SQLCipher key, check SQL integrity and profile ID, and authenticate every rollback receipt. Do not overwrite current files until all checks pass.',
      databaseSourcePath: dbRollback.path,
      receiptSourcePath: rollbackReceiptPath,
      journalPath: item.journalPath,
    );
  }

  RestoreRecoveryDecision _blocked(
    RestoreRecoveryItem item,
    RestoreRecoveryChoice choice,
    RestoreRecoveryReadiness readiness,
    String summary,
  ) =>
      RestoreRecoveryDecision(
        choice: choice,
        readiness: readiness,
        profileId: item.profileId.value,
        summary: summary,
        databaseSourcePath: null,
        receiptSourcePath: null,
        journalPath: item.journalPath,
      );
}
