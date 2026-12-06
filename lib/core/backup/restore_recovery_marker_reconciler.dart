import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';

enum RecoveryMarkerStatus {
  verifiedRollbackAwaitingCleanup,
  cleanupCompleted,
  pendingMarkerNeedsManualReview,
  compensationNeedsManualReview,
  markerInvalid,
  artifactsChanged,
  noMarker,
}

class RecoveryMarkerItem {
  const RecoveryMarkerItem({
    required this.profileId,
    required this.status,
    required this.markerPath,
    required this.originalJournalPath,
    required this.preservedCurrentDatabasePath,
    required this.preservedCurrentReceiptsPath,
    required this.verifiedAttachmentCount,
    required this.verifiedTableCounts,
    required this.explanation,
    this.cleanupCompletedAtUtc,
    this.durableCounterpartExists = false,
    this.durableCounterpartInspectionFailed = false,
  });

  final ProfileId profileId;
  final RecoveryMarkerStatus status;
  final String markerPath;
  final String? originalJournalPath;
  final String? preservedCurrentDatabasePath;
  final String? preservedCurrentReceiptsPath;
  final int? verifiedAttachmentCount;
  final Map<String, int> verifiedTableCounts;
  final String explanation;

  /// Parsed UTC timestamp recorded by the cleanup executor. Null for markers
  /// that have not completed cleanup or whose timestamp is unavailable.
  final DateTime? cleanupCompletedAtUtc;

  /// True only for a pending marker whose durable `.json` counterpart exists.
  /// This is a file-presence signal, not proof that either marker is trusted.
  final bool durableCounterpartExists;

  /// True when the filesystem refused the no-follow counterpart type check.
  /// False does not imply the counterpart was definitely absent in that case.
  final bool durableCounterpartInspectionFailed;
}

class _PendingMarkerDetails {
  const _PendingMarkerDetails({
    required this.profileId,
    required this.summary,
  });

  final ProfileId profileId;
  final String summary;
}

/// Reconciles the durable marker written after a successful rollback.
/// Inspection is read-only. Cleanup is intentionally a separate operation.
class RestoreRecoveryMarkerReconciler {
  String _absoluteNormalizedPath(String value) =>
      p.normalize(p.absolute(value));

  bool _isWithinAbsoluteRoot(String root, String candidate) {
    final absoluteRoot = _absoluteNormalizedPath(root);
    final absoluteCandidate = _absoluteNormalizedPath(candidate);
    return p.isAbsolute(root) &&
        p.isAbsolute(candidate) &&
        p.isWithin(absoluteRoot, absoluteCandidate);
  }

  bool _isExplicitUtcTimestamp(String value) {
    // Validate the persisted proleptic-Gregorian UTC shape directly. Dart's
    // DateTime constructor treats years 0..99 specially as 1900..1999, so
    // using it for validation would incorrectly reject valid four-digit
    // years such as 0001 and 0099.
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,6}))?Z$',
    ).firstMatch(value);
    if (match == null) return false;

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    final second = int.parse(match.group(6)!);

    if (year == 0 ||
        month < 1 ||
        month > 12 ||
        hour > 23 ||
        minute > 59 ||
        second > 59) {
      return false;
    }

    final isLeapYear = year % 400 == 0 || (year % 4 == 0 && year % 100 != 0);
    final daysInMonth = switch (month) {
      2 => isLeapYear ? 29 : 28,
      4 || 6 || 9 || 11 => 30,
      _ => 31,
    };
    return day >= 1 && day <= daysInMonth;
  }

  Future<List<RecoveryMarkerItem>> inspect({
    required Directory stagingRoot,
    required Directory documentsDirectory,
  }) async {
    // Validate the staging directory's final path component without following
    // a symlink. `Directory.exists()` follows links and could otherwise cause
    // inspection to traverse an unexpected directory target.
    final stagingRootType = await FileSystemEntity.type(
      stagingRoot.path,
      followLinks: false,
    );
    if (stagingRootType == FileSystemEntityType.notFound) return const [];
    if (stagingRootType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Recovery staging root must be a real directory, not a symlink or file.',
        stagingRoot.path,
      );
    }
    final results = <RecoveryMarkerItem>[];
    // Do not follow symbolic links in the marker directory. Only regular
    // File entries are eligible for inspection; Link entities are ignored.
    await for (final entity in stagingRoot.list(followLinks: false)) {
      if (entity is! File) {
        continue;
      }
      if (p.basename(entity.path).startsWith('restore_compensation_') &&
          entity.path.endsWith('.json')) {
        results.add(await _inspectCompensationJournal(entity, stagingRoot));
        continue;
      }
      if (!p.basename(entity.path).startsWith('restore_recovery_')) {
        continue;
      }
      if (entity.path.endsWith('.json.pending')) {
        // A staged marker is evidence of an interrupted or failed rename.
        // Inspect only its bounded JSON shape and identity fields. Never
        // promote it automatically or trust paths found inside it.
        final durablePath = entity.path.substring(
          0,
          entity.path.length - '.pending'.length,
        );
        // Check the counterpart without following a symlink. A link at
        // the durable path is not evidence of a regular durable marker file.
        var durableExists = false;
        var durableInspectionFailed = false;
        try {
          final durableType = await FileSystemEntity.type(
            durablePath,
            followLinks: false,
          );
          durableExists = durableType == FileSystemEntityType.file;
        } on FileSystemException {
          // Keep scanning other markers, but surface that counterpart state
          // could not be established instead of treating it as confirmed absent.
          durableInspectionFailed = true;
        }
        final pendingDetails = await _inspectPendingMarker(entity);
        results.add(RecoveryMarkerItem(
          profileId: pendingDetails.profileId,
          status: RecoveryMarkerStatus.pendingMarkerNeedsManualReview,
          markerPath: entity.path,
          originalJournalPath: null,
          preservedCurrentDatabasePath: null,
          preservedCurrentReceiptsPath: null,
          verifiedAttachmentCount: null,
          verifiedTableCounts: const {},
          durableCounterpartExists: durableExists,
          durableCounterpartInspectionFailed: durableInspectionFailed,
          explanation: durableInspectionFailed
              ? 'A pending recovery-marker file was found, but the durable counterpart could not be inspected because of a filesystem error. Pending inspection: ${pendingDetails.summary}. Preserve all related files and require manual recovery review.'
              : (durableExists
                  ? 'Both a pending marker and its durable JSON counterpart exist. Pending inspection: ${pendingDetails.summary}. They may disagree. Preserve both and require manual recovery review; do not promote, overwrite, or delete either automatically.'
                  : 'A pending recovery-marker file was found without its durable JSON counterpart. Pending inspection: ${pendingDetails.summary}. Preserve it and require manual recovery review; do not promote or delete it automatically.'),
        ));
        continue;
      }
      if (!entity.path.endsWith('.json')) {
        continue;
      }
      try {
        results.add(
          await _inspectMarker(entity, stagingRoot, documentsDirectory),
        );
      } on FileSystemException catch (error) {
        // One unreadable durable marker must not prevent inspection of other
        // recovery markers in the same staging directory.
        results.add(RecoveryMarkerItem(
          profileId: const ProfileId('unknown'),
          status: RecoveryMarkerStatus.markerInvalid,
          markerPath: entity.path,
          originalJournalPath: null,
          preservedCurrentDatabasePath: null,
          preservedCurrentReceiptsPath: null,
          verifiedAttachmentCount: null,
          verifiedTableCounts: const {},
          explanation:
              'Durable recovery marker could not be inspected because of a filesystem error: $error. Preserve related artifacts and require manual review.',
        ));
      }
    }
    // Directory iteration order is platform-dependent. Return a stable
    // marker order so recovery review screens and audit logs are predictable.
    results.sort((a, b) => a.markerPath.compareTo(b.markerPath));
    return List.unmodifiable(results);
  }

  Future<RecoveryMarkerItem> _inspectCompensationJournal(
    File file,
    Directory stagingRoot,
  ) async {
    ProfileId? profileId;
    try {
      final entryType = await FileSystemEntity.type(
        file.path,
        followLinks: false,
      );
      if (entryType != FileSystemEntityType.file) {
        throw FileSystemException(
          'Compensation journal is no longer a regular file.',
          file.path,
        );
      }
      final handle = await file.open(mode: FileMode.read);
      late final List<int> bytes;
      try {
        bytes = await handle.read(64 * 1024 + 1);
      } finally {
        await handle.close();
      }
      if (bytes.length > 64 * 1024) {
        throw const FormatException(
          'Compensation journal exceeds the 64 KiB inspection limit.',
        );
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic> ||
          decoded.length != 7 ||
          decoded['v'] != 1 ||
          decoded['profile_id'] is! String ||
          decoded['status'] != 'compensation_in_progress' ||
          decoded['original_journal_path'] is! String ||
          decoded['planned_compensations'] is! List ||
          decoded['preserved_current_database_path'] != null &&
              decoded['preserved_current_database_path'] is! String ||
          decoded['preserved_current_receipts_path'] != null &&
              decoded['preserved_current_receipts_path'] is! String) {
        throw const FormatException('Compensation journal schema is invalid.');
      }
      final id = decoded['profile_id'] as String;
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(id)) {
        throw const FormatException(
            'Compensation journal profile ID is unsafe.');
      }
      profileId = ProfileId(id);
      final filename = p.basename(file.path);
      final expected = RegExp(
        '^restore_compensation_${RegExp.escape(id)}_[A-Za-z0-9_-]{1,128}\\.json\$',
      );
      if (!expected.hasMatch(filename)) {
        throw const FormatException(
            'Compensation journal filename is invalid.');
      }
      final rawJournalPath = decoded['original_journal_path'] as String;
      final normalizedJournalPath = _absoluteNormalizedPath(rawJournalPath);
      if (!_isWithinAbsoluteRoot(stagingRoot.path, rawJournalPath) ||
          p.basename(normalizedJournalPath) != 'restore_commit_${id}.json') {
        throw const FormatException(
            'Original journal path is outside the expected staging area.');
      }
      final planned = decoded['planned_compensations'] as List;
      const allowedOperations = <String>{
        'restore_preserved_current_database',
        'restore_original_database_absence',
        'restore_previous_receipt_directory',
        'restore_displaced_current_receipt_directory',
      };
      if (planned.length > allowedOperations.length ||
          planned.any((value) =>
              value is! String || !allowedOperations.contains(value)) ||
          planned.toSet().length != planned.length) {
        throw const FormatException('Compensation operation list is invalid.');
      }
      return RecoveryMarkerItem(
        profileId: profileId,
        status: RecoveryMarkerStatus.compensationNeedsManualReview,
        markerPath: file.path,
        originalJournalPath: normalizedJournalPath,
        preservedCurrentDatabasePath: null,
        preservedCurrentReceiptsPath: null,
        verifiedAttachmentCount: null,
        verifiedTableCounts: const {},
        explanation:
            'A durable rollback-compensation intent journal exists. Its planned operations may have been interrupted. Preserve all artifacts, authenticate the live database and receipts, and require explicit manual recovery review before profile unlock.',
      );
    } catch (error) {
      return RecoveryMarkerItem(
        profileId: profileId ?? const ProfileId('unknown'),
        status: RecoveryMarkerStatus.markerInvalid,
        markerPath: file.path,
        originalJournalPath: null,
        preservedCurrentDatabasePath: null,
        preservedCurrentReceiptsPath: null,
        verifiedAttachmentCount: null,
        verifiedTableCounts: const {},
        explanation:
            'Compensation journal is invalid or untrusted: $error. Preserve all related artifacts and require manual review.',
      );
    }
  }

  Future<_PendingMarkerDetails> _inspectPendingMarker(File file) async {
    try {
      // Revalidate immediately before opening. Directory enumeration used
      // followLinks:false, but the entry could have changed since it was seen.
      final entryType = await FileSystemEntity.type(
        file.path,
        followLinks: false,
      );
      if (entryType != FileSystemEntityType.file) {
        throw FileSystemException(
          'Pending recovery marker is no longer a regular file.',
          file.path,
        );
      }
      // Read at most one byte beyond the configured limit. Checking
      // `length` and then calling `readAsString` would leave a race where the
      // file could grow between the two operations.
      final handle = await file.open(mode: FileMode.read);
      late final List<int> bytes;
      try {
        bytes = await handle.read(64 * 1024 + 1);
      } finally {
        await handle.close();
      }
      if (bytes.length > 64 * 1024) {
        return const _PendingMarkerDetails(
          profileId: ProfileId('unknown'),
          summary: 'file exceeds the 64 KiB inspection limit',
        );
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic> ||
          decoded.length != 3 ||
          decoded['v'] != 1 ||
          decoded['profile_id'] is! String ||
          decoded['status'] is! String ||
          !{'rollback_applied_verified', 'cleanup_completed'}
              .contains(decoded['status'])) {
        return const _PendingMarkerDetails(
          profileId: ProfileId('unknown'),
          summary: 'JSON shape or required identity fields are invalid',
        );
      }

      final id = decoded['profile_id'] as String;
      // The pending-file inspection intentionally accepts only the three
      // identity fields. Other marker fields and paths remain untrusted.
      // Profile IDs are opaque path components. Accept only the characters
      // used by generated IDs and the documented test/import identifiers.
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(id)) {
        return const _PendingMarkerDetails(
          profileId: ProfileId('unknown'),
          summary: 'embedded profile ID contains unsafe characters',
        );
      }
      final profileId = ProfileId(id);
      final filename = p.basename(file.path);
      final expectedFilename = RegExp(
        r'^restore_recovery_${RegExp.escape(profileId.value)}_[A-Za-z0-9_-]{1,128}\.json\.pending
      );
      if (!expectedFilename.hasMatch(filename)) {
        return const _PendingMarkerDetails(
          profileId: ProfileId('unknown'),
          summary:
              'filename or recovery token does not match the expected safe format',
        );
      }
      return _PendingMarkerDetails(
        profileId: profileId,
        summary:
            'bounded JSON and filename identity checks passed; authenticity and referenced paths remain unverified',
      );
    } catch (error) {
      return _PendingMarkerDetails(
        profileId: const ProfileId('unknown'),
        summary: 'pending JSON could not be safely inspected: $error',
      );
    }
  }

  Future<RecoveryMarkerItem> _inspectMarker(
    File marker,
    Directory stagingRoot,
    Directory documentsDirectory,
  ) async {
    ProfileId? profileId;
    try {
      // Revalidate immediately before opening. This narrows the window in
      // which a regular directory entry could be replaced with a symlink
      // after the no-follow directory scan. Dart's File API does not provide
      // an atomic O_NOFOLLOW open, so this is not a complete TOCTOU defense.
      final markerType = await FileSystemEntity.type(
        marker.path,
        followLinks: false,
      );
      if (markerType != FileSystemEntityType.file) {
        throw FileSystemException(
          'Durable recovery marker is no longer a regular file.',
          marker.path,
        );
      }
      // Durable markers are expected to be small metadata files. Bound the
      // read so a corrupt or replaced file cannot trigger an unbounded
      // allocation during recovery inspection.
      final handle = await marker.open(mode: FileMode.read);
      late final List<int> markerBytes;
      try {
        markerBytes = await handle.read(64 * 1024 + 1);
      } finally {
        await handle.close();
      }
      if (markerBytes.length > 64 * 1024) {
        throw const FormatException(
          'Recovery marker exceeds the 64 KiB inspection limit.',
        );
      }
      final decoded = jsonDecode(utf8.decode(markerBytes));
      const requiredMarkerFields = <String>{
        'v',
        'profile_id',
        'status',
        'original_journal_path',
        'preserved_current_database_path',
        'preserved_current_receipts_path',
        'verified_attachment_count',
        'verified_table_counts',
      };
      const cleanupMarkerFields = <String>{
        'deleted_previous_database',
        'deleted_previous_receipts',
        'deleted_original_journal',
        'cleanup_completed_utc',
      };
      if (decoded is! Map<String, dynamic> ||
          !decoded.keys.toSet().containsAll(requiredMarkerFields) ||
          decoded.keys.any((key) =>
              !requiredMarkerFields.contains(key) &&
              !cleanupMarkerFields.contains(key)) ||
          decoded['v'] != 1 ||
          decoded['profile_id'] is! String ||
          !{'rollback_applied_verified', 'cleanup_completed'}
              .contains(decoded['status']) ||
          decoded['original_journal_path'] is! String ||
          decoded['preserved_current_database_path'] != null &&
              decoded['preserved_current_database_path'] is! String ||
          decoded['preserved_current_receipts_path'] != null &&
              decoded['preserved_current_receipts_path'] is! String ||
          decoded['verified_attachment_count'] is! int ||
          (decoded['verified_attachment_count'] as int) < 0 ||
          decoded['verified_table_counts'] is! Map) {
        throw const FormatException(
            'Recovery marker fields or schema are invalid.');
      }
      final cleanupStatus = decoded['status'] == 'cleanup_completed';
      if (cleanupStatus != cleanupMarkerFields.every(decoded.containsKey) ||
          (!cleanupStatus && cleanupMarkerFields.any(decoded.containsKey))) {
        throw const FormatException(
            'Cleanup marker fields do not match its status.');
      }
      const cleanupBooleanFields = <String>{
        'deleted_previous_database',
        'deleted_previous_receipts',
        'deleted_original_journal',
      };
      if (cleanupBooleanFields.any((field) =>
              decoded.containsKey(field) && decoded[field] is! bool) ||
          cleanupStatus &&
              (decoded['cleanup_completed_utc'] is! String ||
                  !_isExplicitUtcTimestamp(
                      decoded['cleanup_completed_utc'] as String))) {
        throw const FormatException('Cleanup completion metadata is invalid.');
      }

      final embeddedProfileId = decoded['profile_id'] as String;
      // Durable markers must enforce the same path-safe profile identity
      // contract as pending markers before using the value in path checks.
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(embeddedProfileId)) {
        throw const FormatException(
            'Embedded profile ID contains unsafe characters.');
      }
      profileId = ProfileId(embeddedProfileId);

      // Validate the complete basename, not just its prefix. This prevents
      // unexpected suffixes and malformed/empty recovery tokens from being
      // treated as valid durable marker identities.
      final filename = p.basename(marker.path);
      final expectedPrefix = 'restore_recovery_${profileId.value}_';
      if (!filename.startsWith(expectedPrefix) || !filename.endsWith('.json')) {
        throw const FormatException(
            'Marker filename does not match the expected profile/token format.');
      }
      final token = filename.substring(
        expectedPrefix.length,
        filename.length - '.json'.length,
      );
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(token)) {
        throw const FormatException(
            'Recovery marker token is missing or contains unsafe characters.');
      }

      final rawJournalPath = decoded['original_journal_path'] as String;
      final journalPath = _absoluteNormalizedPath(rawJournalPath);
      if (!_isWithinAbsoluteRoot(stagingRoot.path, rawJournalPath) ||
          p.basename(journalPath) != 'restore_commit_${profileId.value}.json') {
        throw const FormatException(
            'Original restore journal path is unexpected.');
      }

      final currentDb = decoded['preserved_current_database_path'];
      final currentReceipts = decoded['preserved_current_receipts_path'];
      String? currentDbPath;
      String? currentReceiptsPath;
      if (currentDb != null) {
        if (currentDb is! String)
          throw const FormatException('Invalid preserved DB path.');
        currentDbPath = _absoluteNormalizedPath(currentDb);
        if (!_isWithinAbsoluteRoot(stagingRoot.path, currentDb) ||
            !p.basename(currentDbPath).startsWith('recovery_current_')) {
          throw const FormatException(
              'Preserved DB path is outside expected staging area.');
        }
      }
      if (currentReceipts != null) {
        if (currentReceipts is! String)
          throw const FormatException('Invalid preserved receipts path.');
        currentReceiptsPath = _absoluteNormalizedPath(currentReceipts);
        final expectedLive = _absoluteNormalizedPath(p.join(
          documentsDirectory.path,
          'private_receipts',
          profileId.value,
        ));
        if (!p.isAbsolute(currentReceipts) ||
            p.dirname(currentReceiptsPath) != p.dirname(expectedLive) ||
            !p
                .basename(currentReceiptsPath)
                .startsWith('${p.basename(expectedLive)}.recovery-') ||
            !p.basename(currentReceiptsPath).endsWith('.displaced')) {
          throw const FormatException(
              'Preserved receipts path is outside expected location.');
        }
      }

      final countsRaw = decoded['verified_table_counts'] as Map;
      final counts = <String, int>{};
      for (final entry in countsRaw.entries) {
        if (entry.key is! String ||
            !RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,127}$')
                .hasMatch(entry.key as String) ||
            entry.value is! int ||
            (entry.value as int) < 0) {
          throw const FormatException('Invalid verified table counts.');
        }
        counts[entry.key as String] = entry.value as int;
      }

      // Inspect artifact types without following symbolic links. A symlink
      // must never satisfy the presence check for a preserved database,
      // receipt directory, or restore journal.
      final journalType = await FileSystemEntity.type(
        journalPath,
        followLinks: false,
      );
      final journalExists = journalType != FileSystemEntityType.notFound;
      final dbType = currentDbPath == null
          ? FileSystemEntityType.notFound
          : await FileSystemEntity.type(currentDbPath, followLinks: false);
      final receiptsType = currentReceiptsPath == null
          ? FileSystemEntityType.notFound
          : await FileSystemEntity.type(currentReceiptsPath,
              followLinks: false);
      final dbExists =
          currentDbPath == null || dbType == FileSystemEntityType.file;
      final receiptsExists = currentReceiptsPath == null ||
          receiptsType == FileSystemEntityType.directory;
      final journalIsRegularFile = journalType == FileSystemEntityType.file;
      final cleanupCompleted = decoded['status'] == 'cleanup_completed';

      // A completed marker is accepted only when the executor recorded all
      // three intended deletions and the original journal is actually absent.
      // This is consistency checking, not cryptographic proof of deletion.
      if (cleanupCompleted &&
          (decoded['deleted_previous_database'] != true ||
              decoded['deleted_previous_receipts'] != true ||
              decoded['deleted_original_journal'] != true ||
              journalExists)) {
        throw const FormatException(
          'Cleanup-completed marker does not match its deletion record or journal state.',
        );
      }

      final status = cleanupCompleted
          ? RecoveryMarkerStatus.cleanupCompleted
          : (journalIsRegularFile && dbExists && receiptsExists
              ? RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup
              : RecoveryMarkerStatus.artifactsChanged);
      return RecoveryMarkerItem(
        profileId: profileId,
        status: status,
        markerPath: marker.path,
        originalJournalPath: journalPath,
        preservedCurrentDatabasePath: currentDbPath,
        preservedCurrentReceiptsPath: currentReceiptsPath,
        verifiedAttachmentCount: decoded['verified_attachment_count'] as int,
        verifiedTableCounts: Map.unmodifiable(counts),
        cleanupCompletedAtUtc: cleanupCompleted
            ? DateTime.parse(decoded['cleanup_completed_utc'] as String).toUtc()
            : null,
        explanation: status == RecoveryMarkerStatus.cleanupCompleted
            ? 'Cleanup is recorded as completed. The live profile must still pass normal authentication before use.'
            : (status == RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup
                ? 'Rollback marker and referenced preservation artifacts are present. Re-authenticate the live profile before considering cleanup.'
                : 'One or more referenced artifacts are missing. Preserve remaining files and require manual review.'),
      );
    } catch (error) {
      return RecoveryMarkerItem(
        profileId: profileId ?? ProfileId('unknown'),
        status: RecoveryMarkerStatus.markerInvalid,
        markerPath: marker.path,
        originalJournalPath: null,
        preservedCurrentDatabasePath: null,
        preservedCurrentReceiptsPath: null,
        verifiedAttachmentCount: null,
        verifiedTableCounts: const {},
        explanation:
            'Recovery marker is invalid or untrusted: $error. Do not delete related artifacts.',
      );
    }
  }
}
,
      );
      if (!expectedFilename.hasMatch(filename)) {
        return const _PendingMarkerDetails(
          profileId: ProfileId('unknown'),
          summary:
              'filename or recovery token does not match the expected safe format',
        );
      }
      return _PendingMarkerDetails(
        profileId: profileId,
        summary:
            'bounded JSON and filename identity checks passed; authenticity and referenced paths remain unverified',
      );
    } catch (error) {
      return _PendingMarkerDetails(
        profileId: const ProfileId('unknown'),
        summary: 'pending JSON could not be safely inspected: $error',
      );
    }
  }

  Future<RecoveryMarkerItem> _inspectMarker(
    File marker,
    Directory stagingRoot,
    Directory documentsDirectory,
  ) async {
    ProfileId? profileId;
    try {
      // Revalidate immediately before opening. This narrows the window in
      // which a regular directory entry could be replaced with a symlink
      // after the no-follow directory scan. Dart's File API does not provide
      // an atomic O_NOFOLLOW open, so this is not a complete TOCTOU defense.
      final markerType = await FileSystemEntity.type(
        marker.path,
        followLinks: false,
      );
      if (markerType != FileSystemEntityType.file) {
        throw FileSystemException(
          'Durable recovery marker is no longer a regular file.',
          marker.path,
        );
      }
      // Durable markers are expected to be small metadata files. Bound the
      // read so a corrupt or replaced file cannot trigger an unbounded
      // allocation during recovery inspection.
      final handle = await marker.open(mode: FileMode.read);
      late final List<int> markerBytes;
      try {
        markerBytes = await handle.read(64 * 1024 + 1);
      } finally {
        await handle.close();
      }
      if (markerBytes.length > 64 * 1024) {
        throw const FormatException(
          'Recovery marker exceeds the 64 KiB inspection limit.',
        );
      }
      final decoded = jsonDecode(utf8.decode(markerBytes));
      const requiredMarkerFields = <String>{
        'v',
        'profile_id',
        'status',
        'original_journal_path',
        'preserved_current_database_path',
        'preserved_current_receipts_path',
        'verified_attachment_count',
        'verified_table_counts',
      };
      const cleanupMarkerFields = <String>{
        'deleted_previous_database',
        'deleted_previous_receipts',
        'deleted_original_journal',
        'cleanup_completed_utc',
      };
      if (decoded is! Map<String, dynamic> ||
          !decoded.keys.toSet().containsAll(requiredMarkerFields) ||
          decoded.keys.any((key) =>
              !requiredMarkerFields.contains(key) &&
              !cleanupMarkerFields.contains(key)) ||
          decoded['v'] != 1 ||
          decoded['profile_id'] is! String ||
          !{'rollback_applied_verified', 'cleanup_completed'}
              .contains(decoded['status']) ||
          decoded['original_journal_path'] is! String ||
          decoded['preserved_current_database_path'] != null &&
              decoded['preserved_current_database_path'] is! String ||
          decoded['preserved_current_receipts_path'] != null &&
              decoded['preserved_current_receipts_path'] is! String ||
          decoded['verified_attachment_count'] is! int ||
          (decoded['verified_attachment_count'] as int) < 0 ||
          decoded['verified_table_counts'] is! Map) {
        throw const FormatException(
            'Recovery marker fields or schema are invalid.');
      }
      final cleanupStatus = decoded['status'] == 'cleanup_completed';
      if (cleanupStatus != cleanupMarkerFields.every(decoded.containsKey) ||
          (!cleanupStatus && cleanupMarkerFields.any(decoded.containsKey))) {
        throw const FormatException(
            'Cleanup marker fields do not match its status.');
      }
      const cleanupBooleanFields = <String>{
        'deleted_previous_database',
        'deleted_previous_receipts',
        'deleted_original_journal',
      };
      if (cleanupBooleanFields.any((field) =>
              decoded.containsKey(field) && decoded[field] is! bool) ||
          cleanupStatus &&
              (decoded['cleanup_completed_utc'] is! String ||
                  !_isExplicitUtcTimestamp(
                      decoded['cleanup_completed_utc'] as String))) {
        throw const FormatException('Cleanup completion metadata is invalid.');
      }

      final embeddedProfileId = decoded['profile_id'] as String;
      // Durable markers must enforce the same path-safe profile identity
      // contract as pending markers before using the value in path checks.
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(embeddedProfileId)) {
        throw const FormatException(
            'Embedded profile ID contains unsafe characters.');
      }
      profileId = ProfileId(embeddedProfileId);

      // Validate the complete basename, not just its prefix. This prevents
      // unexpected suffixes and malformed/empty recovery tokens from being
      // treated as valid durable marker identities.
      final filename = p.basename(marker.path);
      final expectedPrefix = 'restore_recovery_${profileId.value}_';
      if (!filename.startsWith(expectedPrefix) || !filename.endsWith('.json')) {
        throw const FormatException(
            'Marker filename does not match the expected profile/token format.');
      }
      final token = filename.substring(
        expectedPrefix.length,
        filename.length - '.json'.length,
      );
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(token)) {
        throw const FormatException(
            'Recovery marker token is missing or contains unsafe characters.');
      }

      final rawJournalPath = decoded['original_journal_path'] as String;
      final journalPath = _absoluteNormalizedPath(rawJournalPath);
      if (!_isWithinAbsoluteRoot(stagingRoot.path, rawJournalPath) ||
          p.basename(journalPath) != 'restore_commit_${profileId.value}.json') {
        throw const FormatException(
            'Original restore journal path is unexpected.');
      }

      final currentDb = decoded['preserved_current_database_path'];
      final currentReceipts = decoded['preserved_current_receipts_path'];
      String? currentDbPath;
      String? currentReceiptsPath;
      if (currentDb != null) {
        if (currentDb is! String)
          throw const FormatException('Invalid preserved DB path.');
        currentDbPath = _absoluteNormalizedPath(currentDb);
        if (!_isWithinAbsoluteRoot(stagingRoot.path, currentDb) ||
            !p.basename(currentDbPath).startsWith('recovery_current_')) {
          throw const FormatException(
              'Preserved DB path is outside expected staging area.');
        }
      }
      if (currentReceipts != null) {
        if (currentReceipts is! String)
          throw const FormatException('Invalid preserved receipts path.');
        currentReceiptsPath = _absoluteNormalizedPath(currentReceipts);
        final expectedLive = _absoluteNormalizedPath(p.join(
          documentsDirectory.path,
          'private_receipts',
          profileId.value,
        ));
        if (!p.isAbsolute(currentReceipts) ||
            p.dirname(currentReceiptsPath) != p.dirname(expectedLive) ||
            !p
                .basename(currentReceiptsPath)
                .startsWith('${p.basename(expectedLive)}.recovery-') ||
            !p.basename(currentReceiptsPath).endsWith('.displaced')) {
          throw const FormatException(
              'Preserved receipts path is outside expected location.');
        }
      }

      final countsRaw = decoded['verified_table_counts'] as Map;
      final counts = <String, int>{};
      for (final entry in countsRaw.entries) {
        if (entry.key is! String ||
            !RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,127}$')
                .hasMatch(entry.key as String) ||
            entry.value is! int ||
            (entry.value as int) < 0) {
          throw const FormatException('Invalid verified table counts.');
        }
        counts[entry.key as String] = entry.value as int;
      }

      // Inspect artifact types without following symbolic links. A symlink
      // must never satisfy the presence check for a preserved database,
      // receipt directory, or restore journal.
      final journalType = await FileSystemEntity.type(
        journalPath,
        followLinks: false,
      );
      final journalExists = journalType != FileSystemEntityType.notFound;
      final dbType = currentDbPath == null
          ? FileSystemEntityType.notFound
          : await FileSystemEntity.type(currentDbPath, followLinks: false);
      final receiptsType = currentReceiptsPath == null
          ? FileSystemEntityType.notFound
          : await FileSystemEntity.type(currentReceiptsPath,
              followLinks: false);
      final dbExists =
          currentDbPath == null || dbType == FileSystemEntityType.file;
      final receiptsExists = currentReceiptsPath == null ||
          receiptsType == FileSystemEntityType.directory;
      final journalIsRegularFile = journalType == FileSystemEntityType.file;
      final cleanupCompleted = decoded['status'] == 'cleanup_completed';

      // A completed marker is accepted only when the executor recorded all
      // three intended deletions and the original journal is actually absent.
      // This is consistency checking, not cryptographic proof of deletion.
      if (cleanupCompleted &&
          (decoded['deleted_previous_database'] != true ||
              decoded['deleted_previous_receipts'] != true ||
              decoded['deleted_original_journal'] != true ||
              journalExists)) {
        throw const FormatException(
          'Cleanup-completed marker does not match its deletion record or journal state.',
        );
      }

      final status = cleanupCompleted
          ? RecoveryMarkerStatus.cleanupCompleted
          : (journalIsRegularFile && dbExists && receiptsExists
              ? RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup
              : RecoveryMarkerStatus.artifactsChanged);
      return RecoveryMarkerItem(
        profileId: profileId,
        status: status,
        markerPath: marker.path,
        originalJournalPath: journalPath,
        preservedCurrentDatabasePath: currentDbPath,
        preservedCurrentReceiptsPath: currentReceiptsPath,
        verifiedAttachmentCount: decoded['verified_attachment_count'] as int,
        verifiedTableCounts: Map.unmodifiable(counts),
        cleanupCompletedAtUtc: cleanupCompleted
            ? DateTime.parse(decoded['cleanup_completed_utc'] as String).toUtc()
            : null,
        explanation: status == RecoveryMarkerStatus.cleanupCompleted
            ? 'Cleanup is recorded as completed. The live profile must still pass normal authentication before use.'
            : (status == RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup
                ? 'Rollback marker and referenced preservation artifacts are present. Re-authenticate the live profile before considering cleanup.'
                : 'One or more referenced artifacts are missing. Preserve remaining files and require manual review.'),
      );
    } catch (error) {
      return RecoveryMarkerItem(
        profileId: profileId ?? ProfileId('unknown'),
        status: RecoveryMarkerStatus.markerInvalid,
        markerPath: marker.path,
        originalJournalPath: null,
        preservedCurrentDatabasePath: null,
        preservedCurrentReceiptsPath: null,
        verifiedAttachmentCount: null,
        verifiedTableCounts: const {},
        explanation:
            'Recovery marker is invalid or untrusted: $error. Do not delete related artifacts.',
      );
    }
  }
}
,
      );
      if (!expectedFilename.hasMatch(filename)) {
        return const _PendingMarkerDetails(
          profileId: ProfileId('unknown'),
          summary:
              'filename or recovery token does not match the expected safe format',
        );
      }
      return _PendingMarkerDetails(
        profileId: profileId,
        summary:
            'bounded JSON and filename identity checks passed; authenticity and referenced paths remain unverified',
      );
    } catch (error) {
      return _PendingMarkerDetails(
        profileId: const ProfileId('unknown'),
        summary: 'pending JSON could not be safely inspected: $error',
      );
    }
  }

  Future<RecoveryMarkerItem> _inspectMarker(
    File marker,
    Directory stagingRoot,
    Directory documentsDirectory,
  ) async {
    ProfileId? profileId;
    try {
      // Revalidate immediately before opening. This narrows the window in
      // which a regular directory entry could be replaced with a symlink
      // after the no-follow directory scan. Dart's File API does not provide
      // an atomic O_NOFOLLOW open, so this is not a complete TOCTOU defense.
      final markerType = await FileSystemEntity.type(
        marker.path,
        followLinks: false,
      );
      if (markerType != FileSystemEntityType.file) {
        throw FileSystemException(
          'Durable recovery marker is no longer a regular file.',
          marker.path,
        );
      }
      // Durable markers are expected to be small metadata files. Bound the
      // read so a corrupt or replaced file cannot trigger an unbounded
      // allocation during recovery inspection.
      final handle = await marker.open(mode: FileMode.read);
      late final List<int> markerBytes;
      try {
        markerBytes = await handle.read(64 * 1024 + 1);
      } finally {
        await handle.close();
      }
      if (markerBytes.length > 64 * 1024) {
        throw const FormatException(
          'Recovery marker exceeds the 64 KiB inspection limit.',
        );
      }
      final decoded = jsonDecode(utf8.decode(markerBytes));
      const requiredMarkerFields = <String>{
        'v',
        'profile_id',
        'status',
        'original_journal_path',
        'preserved_current_database_path',
        'preserved_current_receipts_path',
        'verified_attachment_count',
        'verified_table_counts',
      };
      const cleanupMarkerFields = <String>{
        'deleted_previous_database',
        'deleted_previous_receipts',
        'deleted_original_journal',
        'cleanup_completed_utc',
      };
      if (decoded is! Map<String, dynamic> ||
          !decoded.keys.toSet().containsAll(requiredMarkerFields) ||
          decoded.keys.any((key) =>
              !requiredMarkerFields.contains(key) &&
              !cleanupMarkerFields.contains(key)) ||
          decoded['v'] != 1 ||
          decoded['profile_id'] is! String ||
          !{'rollback_applied_verified', 'cleanup_completed'}
              .contains(decoded['status']) ||
          decoded['original_journal_path'] is! String ||
          decoded['preserved_current_database_path'] != null &&
              decoded['preserved_current_database_path'] is! String ||
          decoded['preserved_current_receipts_path'] != null &&
              decoded['preserved_current_receipts_path'] is! String ||
          decoded['verified_attachment_count'] is! int ||
          (decoded['verified_attachment_count'] as int) < 0 ||
          decoded['verified_table_counts'] is! Map) {
        throw const FormatException(
            'Recovery marker fields or schema are invalid.');
      }
      final cleanupStatus = decoded['status'] == 'cleanup_completed';
      if (cleanupStatus != cleanupMarkerFields.every(decoded.containsKey) ||
          (!cleanupStatus && cleanupMarkerFields.any(decoded.containsKey))) {
        throw const FormatException(
            'Cleanup marker fields do not match its status.');
      }
      const cleanupBooleanFields = <String>{
        'deleted_previous_database',
        'deleted_previous_receipts',
        'deleted_original_journal',
      };
      if (cleanupBooleanFields.any((field) =>
              decoded.containsKey(field) && decoded[field] is! bool) ||
          cleanupStatus &&
              (decoded['cleanup_completed_utc'] is! String ||
                  !_isExplicitUtcTimestamp(
                      decoded['cleanup_completed_utc'] as String))) {
        throw const FormatException('Cleanup completion metadata is invalid.');
      }

      final embeddedProfileId = decoded['profile_id'] as String;
      // Durable markers must enforce the same path-safe profile identity
      // contract as pending markers before using the value in path checks.
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(embeddedProfileId)) {
        throw const FormatException(
            'Embedded profile ID contains unsafe characters.');
      }
      profileId = ProfileId(embeddedProfileId);

      // Validate the complete basename, not just its prefix. This prevents
      // unexpected suffixes and malformed/empty recovery tokens from being
      // treated as valid durable marker identities.
      final filename = p.basename(marker.path);
      final expectedPrefix = 'restore_recovery_${profileId.value}_';
      if (!filename.startsWith(expectedPrefix) || !filename.endsWith('.json')) {
        throw const FormatException(
            'Marker filename does not match the expected profile/token format.');
      }
      final token = filename.substring(
        expectedPrefix.length,
        filename.length - '.json'.length,
      );
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(token)) {
        throw const FormatException(
            'Recovery marker token is missing or contains unsafe characters.');
      }

      final rawJournalPath = decoded['original_journal_path'] as String;
      final journalPath = _absoluteNormalizedPath(rawJournalPath);
      if (!_isWithinAbsoluteRoot(stagingRoot.path, rawJournalPath) ||
          p.basename(journalPath) != 'restore_commit_${profileId.value}.json') {
        throw const FormatException(
            'Original restore journal path is unexpected.');
      }

      final currentDb = decoded['preserved_current_database_path'];
      final currentReceipts = decoded['preserved_current_receipts_path'];
      String? currentDbPath;
      String? currentReceiptsPath;
      if (currentDb != null) {
        if (currentDb is! String)
          throw const FormatException('Invalid preserved DB path.');
        currentDbPath = _absoluteNormalizedPath(currentDb);
        if (!_isWithinAbsoluteRoot(stagingRoot.path, currentDb) ||
            !p.basename(currentDbPath).startsWith('recovery_current_')) {
          throw const FormatException(
              'Preserved DB path is outside expected staging area.');
        }
      }
      if (currentReceipts != null) {
        if (currentReceipts is! String)
          throw const FormatException('Invalid preserved receipts path.');
        currentReceiptsPath = _absoluteNormalizedPath(currentReceipts);
        final expectedLive = _absoluteNormalizedPath(p.join(
          documentsDirectory.path,
          'private_receipts',
          profileId.value,
        ));
        if (!p.isAbsolute(currentReceipts) ||
            p.dirname(currentReceiptsPath) != p.dirname(expectedLive) ||
            !p
                .basename(currentReceiptsPath)
                .startsWith('${p.basename(expectedLive)}.recovery-') ||
            !p.basename(currentReceiptsPath).endsWith('.displaced')) {
          throw const FormatException(
              'Preserved receipts path is outside expected location.');
        }
      }

      final countsRaw = decoded['verified_table_counts'] as Map;
      final counts = <String, int>{};
      for (final entry in countsRaw.entries) {
        if (entry.key is! String ||
            !RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,127}$')
                .hasMatch(entry.key as String) ||
            entry.value is! int ||
            (entry.value as int) < 0) {
          throw const FormatException('Invalid verified table counts.');
        }
        counts[entry.key as String] = entry.value as int;
      }

      // Inspect artifact types without following symbolic links. A symlink
      // must never satisfy the presence check for a preserved database,
      // receipt directory, or restore journal.
      final journalType = await FileSystemEntity.type(
        journalPath,
        followLinks: false,
      );
      final journalExists = journalType != FileSystemEntityType.notFound;
      final dbType = currentDbPath == null
          ? FileSystemEntityType.notFound
          : await FileSystemEntity.type(currentDbPath, followLinks: false);
      final receiptsType = currentReceiptsPath == null
          ? FileSystemEntityType.notFound
          : await FileSystemEntity.type(currentReceiptsPath,
              followLinks: false);
      final dbExists =
          currentDbPath == null || dbType == FileSystemEntityType.file;
      final receiptsExists = currentReceiptsPath == null ||
          receiptsType == FileSystemEntityType.directory;
      final journalIsRegularFile = journalType == FileSystemEntityType.file;
      final cleanupCompleted = decoded['status'] == 'cleanup_completed';

      // A completed marker is accepted only when the executor recorded all
      // three intended deletions and the original journal is actually absent.
      // This is consistency checking, not cryptographic proof of deletion.
      if (cleanupCompleted &&
          (decoded['deleted_previous_database'] != true ||
              decoded['deleted_previous_receipts'] != true ||
              decoded['deleted_original_journal'] != true ||
              journalExists)) {
        throw const FormatException(
          'Cleanup-completed marker does not match its deletion record or journal state.',
        );
      }

      final status = cleanupCompleted
          ? RecoveryMarkerStatus.cleanupCompleted
          : (journalIsRegularFile && dbExists && receiptsExists
              ? RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup
              : RecoveryMarkerStatus.artifactsChanged);
      return RecoveryMarkerItem(
        profileId: profileId,
        status: status,
        markerPath: marker.path,
        originalJournalPath: journalPath,
        preservedCurrentDatabasePath: currentDbPath,
        preservedCurrentReceiptsPath: currentReceiptsPath,
        verifiedAttachmentCount: decoded['verified_attachment_count'] as int,
        verifiedTableCounts: Map.unmodifiable(counts),
        cleanupCompletedAtUtc: cleanupCompleted
            ? DateTime.parse(decoded['cleanup_completed_utc'] as String).toUtc()
            : null,
        explanation: status == RecoveryMarkerStatus.cleanupCompleted
            ? 'Cleanup is recorded as completed. The live profile must still pass normal authentication before use.'
            : (status == RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup
                ? 'Rollback marker and referenced preservation artifacts are present. Re-authenticate the live profile before considering cleanup.'
                : 'One or more referenced artifacts are missing. Preserve remaining files and require manual review.'),
      );
    } catch (error) {
      return RecoveryMarkerItem(
        profileId: profileId ?? ProfileId('unknown'),
        status: RecoveryMarkerStatus.markerInvalid,
        markerPath: marker.path,
        originalJournalPath: null,
        preservedCurrentDatabasePath: null,
        preservedCurrentReceiptsPath: null,
        verifiedAttachmentCount: null,
        verifiedTableCounts: const {},
        explanation:
            'Recovery marker is invalid or untrusted: $error. Do not delete related artifacts.',
      );
    }
  }
}
,
      );
      if (!expectedFilename.hasMatch(filename)) {
        return const _PendingMarkerDetails(
          profileId: ProfileId('unknown'),
          summary:
              'filename or recovery token does not match the expected safe format',
        );
      }
      return _PendingMarkerDetails(
        profileId: profileId,
        summary:
            'bounded JSON and filename identity checks passed; authenticity and referenced paths remain unverified',
      );
    } catch (error) {
      return _PendingMarkerDetails(
        profileId: const ProfileId('unknown'),
        summary: 'pending JSON could not be safely inspected: $error',
      );
    }
  }

  Future<RecoveryMarkerItem> _inspectMarker(
    File marker,
    Directory stagingRoot,
    Directory documentsDirectory,
  ) async {
    ProfileId? profileId;
    try {
      // Revalidate immediately before opening. This narrows the window in
      // which a regular directory entry could be replaced with a symlink
      // after the no-follow directory scan. Dart's File API does not provide
      // an atomic O_NOFOLLOW open, so this is not a complete TOCTOU defense.
      final markerType = await FileSystemEntity.type(
        marker.path,
        followLinks: false,
      );
      if (markerType != FileSystemEntityType.file) {
        throw FileSystemException(
          'Durable recovery marker is no longer a regular file.',
          marker.path,
        );
      }
      // Durable markers are expected to be small metadata files. Bound the
      // read so a corrupt or replaced file cannot trigger an unbounded
      // allocation during recovery inspection.
      final handle = await marker.open(mode: FileMode.read);
      late final List<int> markerBytes;
      try {
        markerBytes = await handle.read(64 * 1024 + 1);
      } finally {
        await handle.close();
      }
      if (markerBytes.length > 64 * 1024) {
        throw const FormatException(
          'Recovery marker exceeds the 64 KiB inspection limit.',
        );
      }
      final decoded = jsonDecode(utf8.decode(markerBytes));
      const requiredMarkerFields = <String>{
        'v',
        'profile_id',
        'status',
        'original_journal_path',
        'preserved_current_database_path',
        'preserved_current_receipts_path',
        'verified_attachment_count',
        'verified_table_counts',
      };
      const cleanupMarkerFields = <String>{
        'deleted_previous_database',
        'deleted_previous_receipts',
        'deleted_original_journal',
        'cleanup_completed_utc',
      };
      if (decoded is! Map<String, dynamic> ||
          !decoded.keys.toSet().containsAll(requiredMarkerFields) ||
          decoded.keys.any((key) =>
              !requiredMarkerFields.contains(key) &&
              !cleanupMarkerFields.contains(key)) ||
          decoded['v'] != 1 ||
          decoded['profile_id'] is! String ||
          !{'rollback_applied_verified', 'cleanup_completed'}
              .contains(decoded['status']) ||
          decoded['original_journal_path'] is! String ||
          decoded['preserved_current_database_path'] != null &&
              decoded['preserved_current_database_path'] is! String ||
          decoded['preserved_current_receipts_path'] != null &&
              decoded['preserved_current_receipts_path'] is! String ||
          decoded['verified_attachment_count'] is! int ||
          (decoded['verified_attachment_count'] as int) < 0 ||
          decoded['verified_table_counts'] is! Map) {
        throw const FormatException(
            'Recovery marker fields or schema are invalid.');
      }
      final cleanupStatus = decoded['status'] == 'cleanup_completed';
      if (cleanupStatus != cleanupMarkerFields.every(decoded.containsKey) ||
          (!cleanupStatus && cleanupMarkerFields.any(decoded.containsKey))) {
        throw const FormatException(
            'Cleanup marker fields do not match its status.');
      }
      const cleanupBooleanFields = <String>{
        'deleted_previous_database',
        'deleted_previous_receipts',
        'deleted_original_journal',
      };
      if (cleanupBooleanFields.any((field) =>
              decoded.containsKey(field) && decoded[field] is! bool) ||
          cleanupStatus &&
              (decoded['cleanup_completed_utc'] is! String ||
                  !_isExplicitUtcTimestamp(
                      decoded['cleanup_completed_utc'] as String))) {
        throw const FormatException('Cleanup completion metadata is invalid.');
      }

      final embeddedProfileId = decoded['profile_id'] as String;
      // Durable markers must enforce the same path-safe profile identity
      // contract as pending markers before using the value in path checks.
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(embeddedProfileId)) {
        throw const FormatException(
            'Embedded profile ID contains unsafe characters.');
      }
      profileId = ProfileId(embeddedProfileId);

      // Validate the complete basename, not just its prefix. This prevents
      // unexpected suffixes and malformed/empty recovery tokens from being
      // treated as valid durable marker identities.
      final filename = p.basename(marker.path);
      final expectedPrefix = 'restore_recovery_${profileId.value}_';
      if (!filename.startsWith(expectedPrefix) || !filename.endsWith('.json')) {
        throw const FormatException(
            'Marker filename does not match the expected profile/token format.');
      }
      final token = filename.substring(
        expectedPrefix.length,
        filename.length - '.json'.length,
      );
      if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(token)) {
        throw const FormatException(
            'Recovery marker token is missing or contains unsafe characters.');
      }

      final rawJournalPath = decoded['original_journal_path'] as String;
      final journalPath = _absoluteNormalizedPath(rawJournalPath);
      if (!_isWithinAbsoluteRoot(stagingRoot.path, rawJournalPath) ||
          p.basename(journalPath) != 'restore_commit_${profileId.value}.json') {
        throw const FormatException(
            'Original restore journal path is unexpected.');
      }

      final currentDb = decoded['preserved_current_database_path'];
      final currentReceipts = decoded['preserved_current_receipts_path'];
      String? currentDbPath;
      String? currentReceiptsPath;
      if (currentDb != null) {
        if (currentDb is! String)
          throw const FormatException('Invalid preserved DB path.');
        currentDbPath = _absoluteNormalizedPath(currentDb);
        if (!_isWithinAbsoluteRoot(stagingRoot.path, currentDb) ||
            !p.basename(currentDbPath).startsWith('recovery_current_')) {
          throw const FormatException(
              'Preserved DB path is outside expected staging area.');
        }
      }
      if (currentReceipts != null) {
        if (currentReceipts is! String)
          throw const FormatException('Invalid preserved receipts path.');
        currentReceiptsPath = _absoluteNormalizedPath(currentReceipts);
        final expectedLive = _absoluteNormalizedPath(p.join(
          documentsDirectory.path,
          'private_receipts',
          profileId.value,
        ));
        if (!p.isAbsolute(currentReceipts) ||
            p.dirname(currentReceiptsPath) != p.dirname(expectedLive) ||
            !p
                .basename(currentReceiptsPath)
                .startsWith('${p.basename(expectedLive)}.recovery-') ||
            !p.basename(currentReceiptsPath).endsWith('.displaced')) {
          throw const FormatException(
              'Preserved receipts path is outside expected location.');
        }
      }

      final countsRaw = decoded['verified_table_counts'] as Map;
      final counts = <String, int>{};
      for (final entry in countsRaw.entries) {
        if (entry.key is! String ||
            !RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,127}$')
                .hasMatch(entry.key as String) ||
            entry.value is! int ||
            (entry.value as int) < 0) {
          throw const FormatException('Invalid verified table counts.');
        }
        counts[entry.key as String] = entry.value as int;
      }

      // Inspect artifact types without following symbolic links. A symlink
      // must never satisfy the presence check for a preserved database,
      // receipt directory, or restore journal.
      final journalType = await FileSystemEntity.type(
        journalPath,
        followLinks: false,
      );
      final journalExists = journalType != FileSystemEntityType.notFound;
      final dbType = currentDbPath == null
          ? FileSystemEntityType.notFound
          : await FileSystemEntity.type(currentDbPath, followLinks: false);
      final receiptsType = currentReceiptsPath == null
          ? FileSystemEntityType.notFound
          : await FileSystemEntity.type(currentReceiptsPath,
              followLinks: false);
      final dbExists =
          currentDbPath == null || dbType == FileSystemEntityType.file;
      final receiptsExists = currentReceiptsPath == null ||
          receiptsType == FileSystemEntityType.directory;
      final journalIsRegularFile = journalType == FileSystemEntityType.file;
      final cleanupCompleted = decoded['status'] == 'cleanup_completed';

      // A completed marker is accepted only when the executor recorded all
      // three intended deletions and the original journal is actually absent.
      // This is consistency checking, not cryptographic proof of deletion.
      if (cleanupCompleted &&
          (decoded['deleted_previous_database'] != true ||
              decoded['deleted_previous_receipts'] != true ||
              decoded['deleted_original_journal'] != true ||
              journalExists)) {
        throw const FormatException(
          'Cleanup-completed marker does not match its deletion record or journal state.',
        );
      }

      final status = cleanupCompleted
          ? RecoveryMarkerStatus.cleanupCompleted
          : (journalIsRegularFile && dbExists && receiptsExists
              ? RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup
              : RecoveryMarkerStatus.artifactsChanged);
      return RecoveryMarkerItem(
        profileId: profileId,
        status: status,
        markerPath: marker.path,
        originalJournalPath: journalPath,
        preservedCurrentDatabasePath: currentDbPath,
        preservedCurrentReceiptsPath: currentReceiptsPath,
        verifiedAttachmentCount: decoded['verified_attachment_count'] as int,
        verifiedTableCounts: Map.unmodifiable(counts),
        cleanupCompletedAtUtc: cleanupCompleted
            ? DateTime.parse(decoded['cleanup_completed_utc'] as String).toUtc()
            : null,
        explanation: status == RecoveryMarkerStatus.cleanupCompleted
            ? 'Cleanup is recorded as completed. The live profile must still pass normal authentication before use.'
            : (status == RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup
                ? 'Rollback marker and referenced preservation artifacts are present. Re-authenticate the live profile before considering cleanup.'
                : 'One or more referenced artifacts are missing. Preserve remaining files and require manual review.'),
      );
    } catch (error) {
      return RecoveryMarkerItem(
        profileId: profileId ?? ProfileId('unknown'),
        status: RecoveryMarkerStatus.markerInvalid,
        markerPath: marker.path,
        originalJournalPath: null,
        preservedCurrentDatabasePath: null,
        preservedCurrentReceiptsPath: null,
        verifiedAttachmentCount: null,
        verifiedTableCounts: const {},
        explanation:
            'Recovery marker is invalid or untrusted: $error. Do not delete related artifacts.',
      );
    }
  }
}
