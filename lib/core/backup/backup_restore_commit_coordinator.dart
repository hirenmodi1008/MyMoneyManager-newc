import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../database/sqlcipher_profile_database_factory.dart';
import '../profiles/profile_id.dart';
import 'backup_restore_integrity_verifier.dart';
import 'restore_rollback_crypto_authenticator.dart';
import 'restore_destructive_execution_gate.dart';

/// Coordinates a verified restore across the SQLCipher DB and receipt files.
///
/// The caller must stop all profile writers and close the active session first.
/// Filesystem renames are individually atomic on supported local filesystems,
/// but the database and receipt directory cannot be swapped atomically together.
/// A durable journal and rollback copy are therefore retained until completion.
class BackupRestoreCommitCoordinator {
  BackupRestoreCommitCoordinator({
    required SqlCipherProfileDatabaseFactory databaseFactory,
    RestoreRollbackCryptoAuthenticator? liveAuthenticator,
  })  : _databaseFactory = databaseFactory,
        _liveAuthenticator =
            liveAuthenticator ?? RestoreRollbackCryptoAuthenticator();

  final SqlCipherProfileDatabaseFactory _databaseFactory;
  final RestoreRollbackCryptoAuthenticator _liveAuthenticator;

  Future<void> commit({
    required ProfileId profileId,
    required Directory stagingDirectory,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required BackupRestoreIntegrityReport verifiedReport,
  }) async {
    // This is the production destructive-restore boundary. Keep it closed on
    // both platforms until the M210 native C/O/S transaction is fully wired
    // and verified; no legacy path-based fallback may bypass that gate.
    RestoreDestructiveExecutionGate.requireEnabled();

    if (verifiedReport.profileId != profileId ||
        databaseKey.length != 32 ||
        receiptKey.length != 32 ||
        verifiedReport.attachmentCount !=
            verifiedReport.verifiedAttachmentCount) {
      throw StateError(
          'Restore verification report is incomplete or belongs to another profile.');
    }

    final stagedDb = File(p.join(stagingDirectory.path, 'profile.db'));
    final stagedReceipts = Directory(
      p.join(stagingDirectory.path, 'private_receipts', profileId.value),
    );
    if (!await stagedDb.exists() || await stagedDb.length() == 0) {
      throw StateError('Verified staged database is no longer available.');
    }
    if (verifiedReport.attachmentCount > 0 && !await stagedReceipts.exists()) {
      throw StateError('Verified receipt directory is missing from staging.');
    }

    final liveReceipts = Directory(
      p.join(documentsDirectory.path, 'private_receipts', profileId.value),
    );
    final receiptParent = liveReceipts.parent;
    await receiptParent.create(recursive: true);
    final token = DateTime.now().microsecondsSinceEpoch.toString();
    final rollbackReceipts =
        Directory('${liveReceipts.path}.restore-$token.rollback');
    final newReceipts = Directory('${liveReceipts.path}.restore-$token.new');
    // Keep the journal and previous database beside, not inside, the stage.
    // The stage is disposable after the screen returns, while startup recovery
    // scans the app-private temporary root for top-level restore journals.
    final recoveryRoot = stagingDirectory.parent;
    await recoveryRoot.create(recursive: true);
    final journal = File(
      p.join(recoveryRoot.path, 'restore_commit_${profileId.value}.json'),
    );
    final databaseExists = await _databaseFactory.databaseFileExists(profileId);
    final rollbackDbPath = p.join(
      recoveryRoot.path,
      'previous_profile_${profileId.value}.db',
    );

    if (await journal.exists() || await File(rollbackDbPath).exists()) {
      throw StateError(
        'A previous interrupted restore needs recovery before another restore.',
      );
    }

    var oldReceiptsMoved = false;
    var newReceiptsInstalled = false;
    // Arm rollback before invoking the adapter: a failed restore call may already have
    // truncated or replaced the live database before throwing.
    var databaseMutationStarted = false;
    // Once the installed generation has passed live cryptographic
    // authentication, cleanup failures must never enter the rollback path.
    // The durable journal is retained for conservative startup inspection.
    var liveGenerationAuthenticated = false;
    try {
      if (databaseExists) {
        await _databaseFactory.exportClosedEncryptedDatabase(
          profileId: profileId,
          destinationPath: rollbackDbPath,
        );
      }
      await _writeJournal(journal, profileId, 'prepared', rollbackDbPath,
          rollbackReceipts.path, databaseExists);

      if (await liveReceipts.exists()) {
        await liveReceipts.rename(rollbackReceipts.path);
        oldReceiptsMoved = true;
      } else {
        // Preserve the prior absence as an empty rollback artifact so crash
        // recovery can distinguish it from a missing/corrupt rollback copy.
        await rollbackReceipts.create(recursive: true);
      }
      await _writeJournal(journal, profileId, 'old_receipts_preserved',
          rollbackDbPath, rollbackReceipts.path, databaseExists);

      if (await stagedReceipts.exists()) {
        await _copyDirectory(stagedReceipts, newReceipts);
      } else {
        await newReceipts.create(recursive: true);
      }
      await newReceipts.rename(liveReceipts.path);
      newReceiptsInstalled = true;
      await _writeJournal(journal, profileId, 'new_receipts_installed',
          rollbackDbPath, rollbackReceipts.path, databaseExists);

      databaseMutationStarted = true;
      await _databaseFactory.restoreEncryptedDatabase(
        profileId: profileId,
        sourcePath: stagedDb.path,
        databaseKey: databaseKey,
      );
      await _writeJournal(journal, profileId, 'database_installed',
          rollbackDbPath, rollbackReceipts.path, databaseExists);

      // Authenticate the installed generation while rollback artifacts still
      // exist. Any mismatch enters the same rollback path as a commit failure.
      final liveDatabasePath =
          await _databaseFactory.databaseFilePathForRecovery(profileId);
      final liveReport = await _liveAuthenticator.authenticate(
        expectedProfileId: profileId,
        rollbackDatabasePath: liveDatabasePath,
        rollbackReceiptDirectoryPath: liveReceipts.path,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      );
      if (!liveReport.fullyAuthenticated ||
          liveReport.attachmentCount != verifiedReport.attachmentCount ||
          !_sameCounts(liveReport.tableCounts, verifiedReport.tableCounts)) {
        throw StateError(
          'Installed profile failed live cryptographic verification. Previous data will be restored.',
        );
      }

      // Persist the authenticated commit boundary before deleting rollback
      // artifacts. If cleanup is interrupted, startup inspection can
      // distinguish a verified live generation from an incomplete install.
      await _writeJournal(
        journal,
        profileId,
        'live_generation_authenticated',
        rollbackDbPath,
        rollbackReceipts.path,
        databaseExists,
      );
      liveGenerationAuthenticated = true;

      if (await rollbackReceipts.exists()) {
        await rollbackReceipts.delete(recursive: true);
      }
      final oldDb = File(rollbackDbPath);
      if (await oldDb.exists()) await oldDb.delete();
      if (await journal.exists()) await journal.delete();
    } catch (error, stackTrace) {
      // After live authentication, rollback is no longer safe: cleanup may
      // already have removed one or more rollback artifacts. Preserve the
      // journal and remaining artifacts for explicit startup recovery.
      if (liveGenerationAuthenticated) rethrow;

      // Compensate each resource independently. A receipt filesystem error
      // must not prevent restoring the previous SQLCipher database.
      Object? databaseCompensationError;
      Object? receiptCompensationError;

      if (databaseMutationStarted) {
        try {
          if (databaseExists && await File(rollbackDbPath).exists()) {
            await _databaseFactory.restoreEncryptedDatabase(
              profileId: profileId,
              sourcePath: rollbackDbPath,
              databaseKey: databaseKey,
            );
          } else if (!databaseExists) {
            await _databaseFactory.delete(profileId);
          } else {
            throw StateError('Previous database rollback copy is missing.');
          }
        } catch (rollbackError) {
          databaseCompensationError = rollbackError;
        }
      }

      try {
        if (newReceiptsInstalled && await liveReceipts.exists()) {
          await liveReceipts.delete(recursive: true);
        }
        if (oldReceiptsMoved && await rollbackReceipts.exists()) {
          await rollbackReceipts.rename(liveReceipts.path);
        } else if (!oldReceiptsMoved && await rollbackReceipts.exists()) {
          // There was no prior receipt directory. Remove only the synthetic
          // empty marker when it is still empty; never discard user files.
          if (await rollbackReceipts.list().isEmpty) {
            await rollbackReceipts.delete();
          }
        }
      } catch (rollbackError) {
        receiptCompensationError = rollbackError;
      }

      if (databaseCompensationError != null ||
          receiptCompensationError != null) {
        throw StateError(
          'Restore failed ($error). Compensation also failed: '
          'database=$databaseCompensationError; '
          'receipts=$receiptCompensationError. Preserve the journal and all '
          'remaining rollback artifacts for manual recovery.',
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    } finally {
      // Temporary receipt staging cleanup is best-effort. A cleanup exception
      // must not mask the original restore/compensation failure; the durable
      // journal remains the source of truth for interrupted restore recovery.
      try {
        if (await newReceipts.exists()) {
          await newReceipts.delete(recursive: true);
        }
      } catch (_) {
        // Leave the orphaned temporary directory for conservative recovery
        // inspection rather than replacing the primary failure.
      }
    }
  }

  bool _sameCounts(Map<String, int> actual, Map<String, int> expected) {
    if (actual.length != expected.length) return false;
    for (final entry in expected.entries) {
      if (actual[entry.key] != entry.value) return false;
    }
    return true;
  }

  Future<void> _writeJournal(
    File file,
    ProfileId profileId,
    String phase,
    String rollbackDbPath,
    String rollbackReceiptsPath,
    bool hadDatabase,
  ) async {
    await file.writeAsString(
        jsonEncode({
          'v': 1,
          'profile_id': profileId.value,
          'phase': phase,
          'had_database': hadDatabase,
          'rollback_database_path': rollbackDbPath,
          'rollback_receipts_path': rollbackReceiptsPath,
        }),
        flush: true);
  }

  Future<void> _copyDirectory(Directory source, Directory destination) async {
    await destination.create(recursive: true);
    await for (final entity
        in source.list(recursive: true, followLinks: false)) {
      if (entity is Link) {
        throw StateError('Symbolic links are not allowed in restore receipts.');
      }
      final relative = p.relative(entity.path, from: source.path);
      final targetPath = p.join(destination.path, relative);
      if (entity is Directory) {
        await Directory(targetPath).create(recursive: true);
      } else if (entity is File) {
        await File(targetPath).parent.create(recursive: true);
        await entity.copy(targetPath);
        if (await File(targetPath).length() != await entity.length()) {
          throw StateError('Receipt file copy verification failed.');
        }
      }
    }
  }
}
