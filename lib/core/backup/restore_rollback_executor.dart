import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../database/sqlcipher_profile_database_factory.dart';
import '../profiles/profile_id.dart';
import 'backup_restore_crash_recovery.dart';
import 'restore_rollback_crypto_authenticator.dart';

class RestoreRollbackCompensationException implements Exception {
  const RestoreRollbackCompensationException({
    required this.originalError,
    required this.compensationErrors,
  });

  final Object originalError;
  final List<Object> compensationErrors;

  @override
  String toString() => 'Restore rollback failed: $originalError. '
      '${compensationErrors.length} compensation operation(s) also failed: '
      '${compensationErrors.join('; ')}. Preserve all recovery artifacts and keep the profile locked.';
}

class RestoreRollbackExecutionResult {
  const RestoreRollbackExecutionResult({
    required this.profileId,
    required this.verifiedReport,
    required this.recoveryMarkerPath,
    required this.preservedCurrentDatabasePath,
    required this.preservedCurrentReceiptsPath,
  });

  final ProfileId profileId;
  final RestoreRollbackAuthenticationReport verifiedReport;
  final String recoveryMarkerPath;
  final String? preservedCurrentDatabasePath;
  final String preservedCurrentReceiptsPath;
}

/// Executes an explicitly confirmed rollback to the preserved previous
/// generation. Caller must keep the profile locked and stop all writers.
class RestoreRollbackExecutor {
  RestoreRollbackExecutor({
    required SqlCipherProfileDatabaseFactory databaseFactory,
    required RestoreRollbackCryptoAuthenticator authenticator,
  })  : _databaseFactory = databaseFactory,
        _authenticator = authenticator;

  final SqlCipherProfileDatabaseFactory _databaseFactory;
  final RestoreRollbackCryptoAuthenticator _authenticator;

  Future<RestoreRollbackExecutionResult> rollback({
    required RestoreRecoveryItem recoveryItem,
    required Directory stagingRoot,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required RestoreRollbackAuthenticationReport authenticatedRollback,
    required bool userExplicitlyConfirmed,
  }) async {
    final profileId = recoveryItem.profileId;
    if (!userExplicitlyConfirmed) {
      throw StateError('Explicit user confirmation is required.');
    }
    if (recoveryItem.status !=
            RestoreRecoveryStatus.journalNeedsManualRecovery ||
        recoveryItem.journalPath == null ||
        recoveryItem.rollbackDatabasePath == null ||
        recoveryItem.rollbackReceiptsPath == null ||
        recoveryItem.hadDatabase != true) {
      throw StateError(
          'Recovery item is not eligible for previous-generation rollback.');
    }
    if (databaseKey.length != 32 ||
        receiptKey.length != 32 ||
        !authenticatedRollback.fullyAuthenticated ||
        authenticatedRollback.profileId != profileId) {
      throw StateError(
          'A fully authenticated rollback report for this profile is required.');
    }

    final journal = File(recoveryItem.journalPath!);
    final rollbackDb = File(recoveryItem.rollbackDatabasePath!);
    final rollbackReceipts = Directory(recoveryItem.rollbackReceiptsPath!);
    final liveReceipts = Directory(p.join(
      documentsDirectory.path,
      'private_receipts',
      profileId.value,
    ));

    // Revalidate every recovery input immediately before use. `exists()`
    // follows symlinks, so it is not sufficient for untrusted journal paths.
    await _requireRealDirectory(stagingRoot, 'Recovery staging root');
    await _requireRealDirectory(documentsDirectory, 'Documents directory');
    await _requireEntityType(
      journal,
      FileSystemEntityType.file,
      'Recovery journal',
    );
    await _requireEntityType(
      rollbackDb,
      FileSystemEntityType.file,
      'Previous-generation database',
    );
    await _requireEntityType(
      rollbackReceipts,
      FileSystemEntityType.directory,
      'Previous-generation receipt directory',
    );
    final liveReceiptType = await FileSystemEntity.type(
      liveReceipts.path,
      followLinks: false,
    );
    if (liveReceiptType != FileSystemEntityType.notFound &&
        liveReceiptType != FileSystemEntityType.directory) {
      throw StateError(
        'Live receipt path must be absent or a real directory, not a link or special entry.',
      );
    }
    if (await _databaseFactory.databaseFileExists(profileId) !=
        recoveryItem.databaseExists) {
      throw StateError(
          'Database state changed after inspection. Re-scan before recovery.');
    }
    if (await liveReceipts.exists() !=
        recoveryItem.liveReceiptDirectoryExists) {
      throw StateError(
          'Receipt directory state changed after inspection. Re-scan before recovery.');
    }

    final token = DateTime.now().microsecondsSinceEpoch.toString();
    final currentDbPath =
        p.join(stagingRoot.path, 'recovery_current_$token.db');
    final displacedReceipts =
        Directory('${liveReceipts.path}.recovery-$token.displaced');
    final marker = File(p.join(
      stagingRoot.path,
      'restore_recovery_${profileId.value}_$token.json',
    ));

    for (final output in <FileSystemEntity>[
      File(currentDbPath),
      displacedReceipts,
      marker,
    ]) {
      final outputType = await FileSystemEntity.type(
        output.path,
        followLinks: false,
      );
      if (outputType != FileSystemEntityType.notFound) {
        throw StateError(
          'A recovery output path already exists. Re-scan before recovery.',
        );
      }
    }

    final hadCurrentDb = await _databaseFactory.databaseFileExists(profileId);
    var currentDbSaved = false;
    var currentReceiptsMoved = false;
    var rollbackReceiptsInstalled = false;
    var rollbackDatabaseInstalled = false;

    try {
      if (hadCurrentDb) {
        await _databaseFactory.exportClosedEncryptedDatabase(
          profileId: profileId,
          destinationPath: currentDbPath,
        );
        currentDbSaved = true;
      }

      if (await liveReceipts.exists()) {
        await liveReceipts.rename(displacedReceipts.path);
        currentReceiptsMoved = true;
      }
      await rollbackReceipts.rename(liveReceipts.path);
      rollbackReceiptsInstalled = true;

      await _databaseFactory.restoreEncryptedDatabase(
        profileId: profileId,
        sourcePath: rollbackDb.path,
        databaseKey: databaseKey,
      );
      rollbackDatabaseInstalled = true;

      final postRestore = await _authenticator.authenticate(
        expectedProfileId: profileId,
        rollbackDatabasePath:
            await _databaseFactory.databaseFilePathForRecovery(profileId),
        rollbackReceiptDirectoryPath: liveReceipts.path,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      );
      if (!postRestore.fullyAuthenticated ||
          postRestore.profileId != profileId ||
          postRestore.attachmentCount !=
              authenticatedRollback.attachmentCount ||
          !_sameTableCounts(
            postRestore.tableCounts,
            authenticatedRollback.tableCounts,
          )) {
        throw StateError(
          'Post-rollback verification did not match the authenticated previous generation.',
        );
      }

      await marker.writeAsString(
          jsonEncode({
            'v': 1,
            'profile_id': profileId.value,
            'status': 'rollback_applied_verified',
            'original_journal_path': journal.path,
            'preserved_current_database_path':
                currentDbSaved ? currentDbPath : null,
            'preserved_current_receipts_path':
                currentReceiptsMoved ? displacedReceipts.path : null,
            'verified_attachment_count': postRestore.authenticatedReceiptCount,
            'verified_table_counts': postRestore.tableCounts,
          }),
          flush: true);

      return RestoreRollbackExecutionResult(
        profileId: profileId,
        verifiedReport: postRestore,
        recoveryMarkerPath: marker.path,
        preservedCurrentDatabasePath: currentDbSaved ? currentDbPath : null,
        preservedCurrentReceiptsPath:
            currentReceiptsMoved ? displacedReceipts.path : '',
      );
    } catch (error, stackTrace) {
      // Attempt every independent compensation. A failed database restore
      // must not prevent receipt-directory compensation, and a failed receipt
      // operation must not prevent the remaining preservation attempt.
      // Never delete recovery artifacts from this failure path.
      final compensationErrors = <Object>[];
      final compensationJournal = File(p.join(
        stagingRoot.path,
        'restore_compensation_${profileId.value}_$token.json',
      ));
      final plannedCompensations = <String>[
        if (rollbackDatabaseInstalled && currentDbSaved)
          'restore_preserved_current_database',
        if (rollbackDatabaseInstalled && !currentDbSaved && !hadCurrentDb)
          'restore_original_database_absence',
        if (rollbackReceiptsInstalled) 'restore_previous_receipt_directory',
        if (currentReceiptsMoved) 'restore_displaced_current_receipt_directory',
      ];
      var compensationJournalCreated = false;
      try {
        // Persist intent before the first compensation operation. If the
        // process dies during compensation, startup inspection can detect
        // this journal and require manual recovery rather than unlocking.
        await compensationJournal.create(exclusive: true);
        await compensationJournal.writeAsString(
            jsonEncode({
              'v': 1,
              'profile_id': profileId.value,
              'status': 'compensation_in_progress',
              'original_journal_path': journal.path,
              'preserved_current_database_path':
                  currentDbSaved ? currentDbPath : null,
              'preserved_current_receipts_path':
                  currentReceiptsMoved ? displacedReceipts.path : null,
              'planned_compensations': plannedCompensations,
            }),
            mode: FileMode.writeOnly,
            flush: true);
        compensationJournalCreated = true;
      } catch (journalError) {
        compensationErrors.add(
          StateError(
              'Could not persist compensation recovery journal: $journalError'),
        );
      }

      Future<void> attemptCompensation(
          Future<void> Function() operation) async {
        try {
          await operation();
        } catch (compensationError) {
          compensationErrors.add(compensationError);
        }
      }

      if (rollbackDatabaseInstalled) {
        if (currentDbSaved) {
          await attemptCompensation(() async {
            if (await File(currentDbPath).exists()) {
              await _databaseFactory.restoreEncryptedDatabase(
                profileId: profileId,
                sourcePath: currentDbPath,
                databaseKey: databaseKey,
              );
            }
          });
        } else if (!hadCurrentDb) {
          // The pre-recovery state had no live database. If installing the
          // previous generation fails later, restore that absence rather than
          // leaving a database whose receipt directory was moved back.
          await attemptCompensation(() => _databaseFactory.delete(profileId));
        }
      }
      if (rollbackReceiptsInstalled) {
        await attemptCompensation(() async {
          if (await liveReceipts.exists()) {
            await liveReceipts.rename(rollbackReceipts.path);
          }
        });
      }
      if (currentReceiptsMoved) {
        await attemptCompensation(() async {
          if (await displacedReceipts.exists()) {
            await displacedReceipts.rename(liveReceipts.path);
          }
        });
      }

      if (compensationErrors.isEmpty && compensationJournalCreated) {
        try {
          // A missing journal means all compensations completed in-process.
          // If the process crashes before this deletion, startup conservatively
          // treats the remaining intent journal as requiring manual review.
          await compensationJournal.delete();
        } catch (journalCleanupError) {
          compensationErrors.add(
            StateError(
                'Could not retire completed compensation journal: $journalCleanupError'),
          );
        }
      }

      if (compensationErrors.isNotEmpty) {
        Error.throwWithStackTrace(
          RestoreRollbackCompensationException(
            originalError: error,
            compensationErrors: List.unmodifiable(compensationErrors),
          ),
          stackTrace,
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  bool _sameTableCounts(Map<String, int> actual, Map<String, int> expected) {
    if (actual.length != expected.length) return false;
    for (final entry in expected.entries) {
      if (actual[entry.key] != entry.value) return false;
    }
    return true;
  }

  Future<void> _requireRealDirectory(
    Directory directory,
    String description,
  ) async {
    await _requireEntityType(
      directory,
      FileSystemEntityType.directory,
      description,
    );
  }

  Future<void> _requireEntityType(
    FileSystemEntity entity,
    FileSystemEntityType expected,
    String description,
  ) async {
    final actual = await FileSystemEntity.type(
      entity.path,
      followLinks: false,
    );
    if (actual != expected) {
      throw StateError(
        '$description must be a real ${expected.toString().split('.').last} filesystem entry.',
      );
    }
  }
}
