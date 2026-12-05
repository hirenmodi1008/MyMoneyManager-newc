import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';
import 'restore_recovery_marker_reconciler.dart';
import 'restore_rollback_crypto_authenticator.dart';
import 'restore_cleanup_exclusive_gate.dart';
import 'atomic_json_file_writer.dart';

class VerifiedRestoreCleanupResult {
  const VerifiedRestoreCleanupResult({
    required this.profileId,
    required this.markerPath,
    required this.deletedPreviousDatabase,
    required this.deletedPreviousReceipts,
    required this.deletedOriginalJournal,
    required this.retainedCurrentDatabasePath,
    required this.retainedCurrentReceiptsPath,
    required this.liveAuthentication,
  });

  final ProfileId profileId;
  final String markerPath;
  final bool deletedPreviousDatabase;
  final bool deletedPreviousReceipts;
  final bool deletedOriginalJournal;
  final String? retainedCurrentDatabasePath;
  final String? retainedCurrentReceiptsPath;
  final RestoreRollbackAuthenticationReport liveAuthentication;
}

/// Removes only superseded previous-generation recovery artifacts after
/// explicit confirmation and fresh authentication of the live generation.
/// The preserved pre-rollback/current-generation copies are intentionally
/// retained for a separate retention decision.
class VerifiedRestoreCleanupExecutor {
  VerifiedRestoreCleanupExecutor({
    required RestoreRollbackCryptoAuthenticator authenticator,
  }) : _authenticator = authenticator;

  final RestoreRollbackCryptoAuthenticator _authenticator;
  final RestoreCleanupExclusiveGate _cleanupGate =
      RestoreCleanupExclusiveGate();
  final AtomicJsonFileWriter _markerWriter = AtomicJsonFileWriter();

  Future<Map<String, dynamic>> _readBoundedJsonMap(
    File file, {
    required int maximumBytes,
    required String description,
  }) async {
    // Recheck the directory entry without following links before opening it.
    // This narrows, but cannot eliminate, the replacement race because Dart's
    // File API does not expose an atomic O_NOFOLLOW open on all target platforms.
    final entityType = await FileSystemEntity.type(
      file.path,
      followLinks: false,
    );
    if (entityType != FileSystemEntityType.file) {
      throw StateError(
          '$description must be a regular file, not a link or special entry.');
    }

    final handle = await file.open(mode: FileMode.read);
    late final List<int> bytes;
    try {
      bytes = await handle.read(maximumBytes + 1);
    } finally {
      await handle.close();
    }
    if (bytes.length > maximumBytes) {
      throw StateError(
          '$description exceeds the $maximumBytes-byte inspection limit.');
    }

    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw StateError('$description must contain a JSON object.');
    }
    return decoded;
  }

  Future<VerifiedRestoreCleanupResult> cleanup({
    required RecoveryMarkerItem markerItem,
    required Directory stagingRoot,
    required Directory documentsDirectory,
    required String liveDatabasePath,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required bool userExplicitlyConfirmed,
  }) {
    return _cleanupGate.run(() => _cleanupExclusive(
          markerItem: markerItem,
          stagingRoot: stagingRoot,
          documentsDirectory: documentsDirectory,
          liveDatabasePath: liveDatabasePath,
          databaseKey: databaseKey,
          receiptKey: receiptKey,
          userExplicitlyConfirmed: userExplicitlyConfirmed,
        ));
  }

  Future<VerifiedRestoreCleanupResult> _cleanupExclusive({
    required RecoveryMarkerItem markerItem,
    required Directory stagingRoot,
    required Directory documentsDirectory,
    required String liveDatabasePath,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required bool userExplicitlyConfirmed,
  }) async {
    if (!userExplicitlyConfirmed) {
      throw StateError(
          'Explicit user confirmation is required before cleanup.');
    }
    if (markerItem.status !=
            RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup ||
        markerItem.profileId.value == 'unknown' ||
        markerItem.originalJournalPath == null) {
      throw StateError('Recovery marker is not eligible for cleanup.');
    }
    if (databaseKey.length != 32 || receiptKey.length != 32) {
      throw ArgumentError('Both profile keys must contain exactly 32 bytes.');
    }

    final marker = File(markerItem.markerPath);
    final journal = File(markerItem.originalJournalPath!);
    // Avoid exists()/readAsString() here: those follow links and the latter
    // performs an unbounded allocation. Both metadata files are revalidated
    // as regular files and read with strict size limits below.

    // The caller's markerItem may have been inspected earlier. Re-read the
    // durable marker and ensure its critical snapshot still matches before
    // trusting the previously inspected object.
    final markerJson = await _readBoundedJsonMap(
      marker,
      maximumBytes: 64 * 1024,
      description: 'Recovery marker',
    );
    if (markerJson['v'] != 1 ||
        markerJson['status'] != 'rollback_applied_verified' ||
        markerJson['profile_id'] != markerItem.profileId.value ||
        p.normalize(markerJson['original_journal_path'] as String? ?? '') !=
            p.normalize(journal.path) ||
        markerJson['verified_attachment_count'] !=
            markerItem.verifiedAttachmentCount ||
        !_sameCounts(_decodeCounts(markerJson['verified_table_counts']),
            markerItem.verifiedTableCounts) ||
        markerJson['preserved_current_database_path'] !=
            markerItem.preservedCurrentDatabasePath ||
        markerJson['preserved_current_receipts_path'] !=
            markerItem.preservedCurrentReceiptsPath) {
      throw StateError(
        'Recovery marker changed since inspection. Re-inspect and require manual review.',
      );
    }

    final journalJson = await _readBoundedJsonMap(
      journal,
      maximumBytes: 256 * 1024,
      description: 'Restore journal',
    );
    if (journalJson['v'] != 1 ||
        journalJson['profile_id'] != markerItem.profileId.value ||
        journalJson['rollback_database_path'] is! String ||
        journalJson['rollback_receipts_path'] is! String ||
        journalJson['had_database'] != true) {
      throw StateError(
          'Original restore journal is invalid or not eligible for cleanup.');
    }

    final rollbackDbPath =
        p.normalize(journalJson['rollback_database_path'] as String);
    final rollbackReceiptsPath =
        p.normalize(journalJson['rollback_receipts_path'] as String);
    final expectedDbPath = p.normalize(p.join(
      stagingRoot.path,
      'previous_profile_${markerItem.profileId.value}.db',
    ));
    final liveReceiptPath = p.normalize(p.join(
      documentsDirectory.path,
      'private_receipts',
      markerItem.profileId.value,
    ));
    if (rollbackDbPath != expectedDbPath ||
        !p.isWithin(stagingRoot.path, rollbackDbPath) ||
        !rollbackReceiptsPath.startsWith('$liveReceiptPath.restore-') ||
        !rollbackReceiptsPath.endsWith('.rollback') ||
        p.dirname(rollbackReceiptsPath) != p.dirname(liveReceiptPath)) {
      throw StateError('Rollback artifact paths failed safety validation.');
    }

    final liveReport = await _authenticator.authenticate(
      expectedProfileId: markerItem.profileId,
      rollbackDatabasePath: liveDatabasePath,
      rollbackReceiptDirectoryPath: liveReceiptPath,
      databaseKey: databaseKey,
      receiptKey: receiptKey,
    );
    if (!liveReport.fullyAuthenticated ||
        liveReport.attachmentCount != markerItem.verifiedAttachmentCount ||
        !_sameCounts(liveReport.tableCounts, markerItem.verifiedTableCounts)) {
      throw StateError(
          'Live profile authentication does not match the verified rollback marker.');
    }

    // Cleanup is allowed only when both expected rollback artifacts still
    // exist as ordinary filesystem objects. Missing artifacts indicate an
    // interrupted or externally modified recovery and require manual review.
    final previousDb = File(rollbackDbPath);
    final previousReceipts = Directory(rollbackReceiptsPath);
    if (!await previousDb.exists() || !await previousReceipts.exists()) {
      throw StateError(
        'A rollback artifact is missing. Preserve remaining files and require manual review.',
      );
    }

    final dbType = await FileSystemEntity.type(
      previousDb.path,
      followLinks: false,
    );
    final receiptsType = await FileSystemEntity.type(
      previousReceipts.path,
      followLinks: false,
    );
    if (dbType != FileSystemEntityType.file ||
        receiptsType != FileSystemEntityType.directory) {
      throw StateError(
        'Rollback artifacts must be regular files/directories, not links or special filesystem objects.',
      );
    }

    // Remove only the superseded pre-restore generation. Preserve the
    // pre-rollback/current-generation copies for a separate retention policy.
    await previousDb.delete();
    await previousReceipts.delete(recursive: true);
    if (await journal.exists()) await journal.delete();

    markerJson['status'] = 'cleanup_completed';
    markerJson['cleanup_completed_utc'] =
        DateTime.now().toUtc().toIso8601String();
    markerJson['deleted_previous_database'] = !await previousDb.exists();
    markerJson['deleted_previous_receipts'] = !await previousReceipts.exists();
    markerJson['deleted_original_journal'] = !await journal.exists();
    await _markerWriter.write(
      destination: marker,
      value: markerJson,
    );

    return VerifiedRestoreCleanupResult(
      profileId: markerItem.profileId,
      markerPath: marker.path,
      deletedPreviousDatabase: !await previousDb.exists(),
      deletedPreviousReceipts: !await previousReceipts.exists(),
      deletedOriginalJournal: !await journal.exists(),
      retainedCurrentDatabasePath: markerItem.preservedCurrentDatabasePath,
      retainedCurrentReceiptsPath: markerItem.preservedCurrentReceiptsPath,
      liveAuthentication: liveReport,
    );
  }

  Map<String, int> _decodeCounts(Object? raw) {
    if (raw is! Map) {
      throw StateError('Recovery marker table counts are malformed.');
    }
    final result = <String, int>{};
    for (final entry in raw.entries) {
      if (entry.key is! String ||
          entry.value is! int ||
          (entry.value as int) < 0) {
        throw StateError('Recovery marker table counts are malformed.');
      }
      result[entry.key as String] = entry.value as int;
    }
    return result;
  }

  bool _sameCounts(Map<String, int> a, Map<String, int> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }
}
