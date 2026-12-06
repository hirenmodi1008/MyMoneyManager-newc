import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';
import '../database/sqlcipher_profile_database_factory.dart';

enum RestoreRecoveryStatus {
  noPendingRestore,
  journalNeedsManualRecovery,
  journalInvalid,
}

class RestoreRecoveryItem {
  const RestoreRecoveryItem({
    required this.profileId,
    required this.status,
    required this.phase,
    required this.journalPath,
    required this.databaseRollbackExists,
    required this.receiptRollbackExists,
    required this.liveReceiptDirectoryExists,
    required this.databaseExists,
    required this.rollbackDatabasePath,
    required this.rollbackReceiptsPath,
    required this.hadDatabase,
    required this.explanation,
  });

  final ProfileId profileId;
  final RestoreRecoveryStatus status;
  final String? phase;
  final String? journalPath;
  final bool databaseRollbackExists;
  final bool receiptRollbackExists;
  final bool liveReceiptDirectoryExists;
  final bool databaseExists;
  final String? rollbackDatabasePath;
  final String? rollbackReceiptsPath;
  final bool? hadDatabase;
  final String explanation;
}

/// Read-only startup inspection for restore journals.
///
/// This deliberately does not mutate data. A journal can describe an
/// interrupted multi-resource operation, but the journal alone cannot prove
/// whether the database and receipt directory represent the same generation.
class BackupRestoreCrashRecovery {
  BackupRestoreCrashRecovery({
    required SqlCipherProfileDatabaseFactory databaseFactory,
  }) : _databaseFactory = databaseFactory;

  final SqlCipherProfileDatabaseFactory _databaseFactory;

  Future<List<RestoreRecoveryItem>> inspect({
    required Directory stagingRoot,
    required Directory documentsDirectory,
  }) async {
    // Check the final directory entries without following symlinks. The
    // recovery scanner must not enumerate an unexpected directory target.
    final stagingRootType = await FileSystemEntity.type(
      stagingRoot.path,
      followLinks: false,
    );
    if (stagingRootType == FileSystemEntityType.notFound) return const [];
    if (stagingRootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Restore staging root must be a real directory, not a symlink or file.',
        stagingRoot.path,
      );
    }
    final documentsDirectoryType = await FileSystemEntity.type(
      documentsDirectory.path,
      followLinks: false,
    );
    if (documentsDirectoryType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Documents directory must be a real directory, not a symlink or file.',
        documentsDirectory.path,
      );
    }
    final items = <RestoreRecoveryItem>[];
    await for (final entity in stagingRoot.list(followLinks: false)) {
      final basename = p.basename(entity.path);
      if (!basename.startsWith('restore_commit_') ||
          !basename.endsWith('.json')) {
        continue;
      }
      // Include matching links and special entries in inspection. Silently
      // skipping a journal-shaped symlink could hide an interrupted restore.
      items.add(await _inspectJournal(
        File(entity.path),
        stagingRoot,
        documentsDirectory,
      ));
    }
    // Directory iteration order differs across filesystems. Stable ordering
    // keeps the recovery review UI and diagnostics deterministic.
    items.sort((a, b) => (a.journalPath ?? '').compareTo(b.journalPath ?? ''));
    return List.unmodifiable(items);
  }

  Future<RestoreRecoveryItem> _inspectJournal(
    File journal,
    Directory stagingRoot,
    Directory documentsDirectory,
  ) async {
    ProfileId? id;
    String? phase;
    var dbRollbackExists = false;
    var receiptRollbackExists = false;
    var liveReceiptExists = false;
    var databaseExists = false;
    try {
      // Treat the journal as untrusted input. Reject links/special entries and
      // cap reads before decoding so startup inspection cannot follow a
      // journal symlink or allocate unbounded memory for a crafted file.
      const maximumJournalBytes = 64 * 1024;
      final entityType = await FileSystemEntity.type(
        journal.path,
        followLinks: false,
      );
      if (entityType != FileSystemEntityType.file) {
        throw const FormatException(
          'Restore journal must be a regular file, not a link or special entry.',
        );
      }
      final handle = await journal.open(mode: FileMode.read);
      late final List<int> journalBytes;
      try {
        journalBytes = await handle.read(maximumJournalBytes + 1);
      } finally {
        await handle.close();
      }
      if (journalBytes.length > maximumJournalBytes) {
        throw const FormatException(
            'Restore journal exceeds the 64 KiB size limit.');
      }
      final decoded =
          jsonDecode(utf8.decode(journalBytes, allowMalformed: false));
      if (decoded is! Map<String, dynamic> ||
          decoded['v'] != 1 ||
          decoded['profile_id'] is! String ||
          decoded['phase'] is! String ||
          decoded['had_database'] is! bool ||
          decoded['rollback_database_path'] is! String ||
          decoded['rollback_receipts_path'] is! String) {
        throw const FormatException('Invalid restore journal fields.');
      }

      final embeddedProfileId = decoded['profile_id'] as String;
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(embeddedProfileId)) {
        throw const FormatException(
            'Embedded profile ID contains unsafe characters.');
      }
      id = ProfileId(embeddedProfileId);
      phase = decoded['phase'] as String;
      const phases = {
        'prepared',
        'old_receipts_preserved',
        'new_receipts_installed',
        'database_installed',
        'live_generation_authenticated',
      };
      if (!phases.contains(phase)) {
        throw const FormatException('Unknown restore journal phase.');
      }
      final expectedName = 'restore_commit_${id.value}.json';
      if (p.basename(journal.path) != expectedName) {
        throw const FormatException('Journal filename and profile ID differ.');
      }

      final rollbackDbPath = p.normalize(
        decoded['rollback_database_path'] as String,
      );
      final rollbackReceiptsPath = p.normalize(
        decoded['rollback_receipts_path'] as String,
      );
      final expectedDbPath = p.join(
        stagingRoot.path,
        'previous_profile_${id.value}.db',
      );
      if (rollbackDbPath != p.normalize(expectedDbPath) ||
          !p.isWithin(stagingRoot.path, rollbackDbPath)) {
        throw const FormatException(
            'Database rollback path is outside staging.');
      }

      // The receipt rollback path is expected to be a sibling of the live
      // profile receipt directory, with the generated restore suffix.
      final liveReceiptPath = p.join(
        documentsDirectory.path,
        'private_receipts',
        id.value,
      );
      final prefix = '$liveReceiptPath.restore-';
      if (!rollbackReceiptsPath.startsWith(prefix) ||
          !rollbackReceiptsPath.endsWith('.rollback') ||
          p.dirname(rollbackReceiptsPath) != p.dirname(liveReceiptPath)) {
        throw const FormatException('Receipt rollback path is unexpected.');
      }

      final dbRollback = File(rollbackDbPath);
      final receiptRollback = Directory(rollbackReceiptsPath);
      final liveReceipt = Directory(liveReceiptPath);
      dbRollbackExists = await dbRollback.exists();
      receiptRollbackExists = await receiptRollback.exists();
      liveReceiptExists = await liveReceipt.exists();
      databaseExists = await _databaseFactory.databaseFileExists(id);

      final hadDatabase = decoded['had_database'] as bool;
      final explanation = _explain(
        phase,
        hadDatabase,
        dbRollbackExists,
        receiptRollbackExists,
        liveReceiptExists,
        databaseExists,
      );
      return RestoreRecoveryItem(
        profileId: id,
        status: RestoreRecoveryStatus.journalNeedsManualRecovery,
        phase: phase,
        journalPath: journal.path,
        databaseRollbackExists: dbRollbackExists,
        receiptRollbackExists: receiptRollbackExists,
        liveReceiptDirectoryExists: liveReceiptExists,
        databaseExists: databaseExists,
        rollbackDatabasePath: rollbackDbPath,
        rollbackReceiptsPath: rollbackReceiptsPath,
        hadDatabase: hadDatabase,
        explanation: explanation,
      );
    } catch (error) {
      return RestoreRecoveryItem(
        profileId: id ?? ProfileId('unknown'),
        status: RestoreRecoveryStatus.journalInvalid,
        phase: phase,
        journalPath: journal.path,
        databaseRollbackExists: dbRollbackExists,
        receiptRollbackExists: receiptRollbackExists,
        liveReceiptDirectoryExists: liveReceiptExists,
        databaseExists: databaseExists,
        rollbackDatabasePath: null,
        rollbackReceiptsPath: null,
        hadDatabase: null,
        explanation:
            'Journal could not be trusted: $error. Do not alter or delete its artifacts automatically.',
      );
    }
  }

  String _explain(
    String phase,
    bool hadDatabase,
    bool dbRollback,
    bool receiptRollback,
    bool liveReceipts,
    bool databaseExists,
  ) {
    final dbState = hadDatabase
        ? (dbRollback
            ? 'previous database rollback copy exists'
            : 'previous database rollback copy is missing')
        : 'profile had no database before restore';
    final receiptState = receiptRollback
        ? 'previous receipt directory is preserved'
        : 'no previous receipt directory rollback copy is present';
    final liveState = liveReceipts
        ? 'a live receipt directory exists'
        : 'live receipt directory is missing';
    final currentDb = databaseExists
        ? 'a profile database file exists'
        : 'profile database file is missing';

    if (phase == 'live_generation_authenticated') {
      return 'The live generation passed cryptographic authentication before cleanup was interrupted. '
          '$dbState; $receiptState; $liveState; $currentDb. '
          'This inspection is read-only. Do not roll back automatically; review remaining artifacts and complete cleanup explicitly.';
    }
    return 'Interrupted restore phase: $phase. $dbState; $receiptState; $liveState; $currentDb. '
        'This inspection is read-only. Require an explicit recovery decision after validating both data generations.';
  }
}
