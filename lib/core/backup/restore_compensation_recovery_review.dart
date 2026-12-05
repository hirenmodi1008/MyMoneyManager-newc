import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';
import 'restore_recovery_marker_reconciler.dart';

enum CompensationArtifactState {
  present,
  missing,
  unsafeOrUnknown,
}

/// Read-only observations made while preparing manual compensation recovery.
class RestoreCompensationRecoveryReview {
  const RestoreCompensationRecoveryReview({
    required this.profileId,
    required this.markerPath,
    required this.originalJournalState,
    required this.liveDatabaseState,
    required this.liveReceiptDirectoryState,
    required this.plannedCompensations,
    required this.summary,
  });

  final ProfileId profileId;
  final String markerPath;
  final CompensationArtifactState originalJournalState;
  final CompensationArtifactState liveDatabaseState;
  final CompensationArtifactState liveReceiptDirectoryState;
  final List<String> plannedCompensations;
  final String summary;

  /// A review is never permission to mutate data or unlock a profile.
  bool get canMutate => false;
  bool get canUnlockProfile => false;
  bool get requiresFreshCryptographicAuthentication => true;
}

/// Revalidates the durable compensation intent and records current filesystem
/// observations. It does not execute compensation, authenticate SQLCipher or
/// receipt ciphertext, delete artifacts, or authorize profile unlock.
class RestoreCompensationRecoveryReviewPlanner {
  RestoreCompensationRecoveryReviewPlanner({
    required Future<String> Function(ProfileId profileId) databasePathResolver,
  }) : _databasePathResolver = databasePathResolver;

  final Future<String> Function(ProfileId profileId) _databasePathResolver;

  Future<RestoreCompensationRecoveryReview> inspect({
    required RecoveryMarkerItem item,
    required Directory stagingRoot,
    required Directory documentsDirectory,
  }) async {
    if (item.status != RecoveryMarkerStatus.compensationNeedsManualReview ||
        item.profileId.value == 'unknown') {
      throw StateError('A trusted compensation-review candidate is required.');
    }

    final rootType = await FileSystemEntity.type(
      stagingRoot.path,
      followLinks: false,
    );
    final documentsType = await FileSystemEntity.type(
      documentsDirectory.path,
      followLinks: false,
    );
    if (rootType != FileSystemEntityType.directory ||
        documentsType != FileSystemEntityType.directory) {
      throw StateError('Recovery roots must be real directories.');
    }

    final markerPath = p.normalize(p.absolute(item.markerPath));
    if (p.dirname(markerPath) != p.normalize(p.absolute(stagingRoot.path))) {
      throw StateError('Compensation journal is outside the staging root.');
    }
    final markerNamePattern = RegExp(
      '^restore_compensation_${RegExp.escape(item.profileId.value)}_[A-Za-z0-9_-]{1,128}\\.json\$',
    );
    if (!markerNamePattern.hasMatch(p.basename(markerPath))) {
      throw StateError(
          'Compensation journal filename does not match the profile.');
    }

    final marker = File(markerPath);
    final markerType = await FileSystemEntity.type(
      markerPath,
      followLinks: false,
    );
    if (markerType != FileSystemEntityType.file) {
      throw StateError(
          'Compensation journal is missing or is not a regular file.');
    }
    final markerHandle = await marker.open(mode: FileMode.read);
    late final List<int> markerBytes;
    try {
      markerBytes = await markerHandle.read(64 * 1024 + 1);
    } finally {
      await markerHandle.close();
    }
    if (markerBytes.length > 64 * 1024) {
      throw const FormatException(
          'Compensation journal exceeds the 64 KiB limit.');
    }

    final decoded = jsonDecode(utf8.decode(markerBytes));
    if (decoded is! Map<String, dynamic> ||
        decoded.length != 7 ||
        decoded['v'] != 1 ||
        decoded['profile_id'] != item.profileId.value ||
        decoded['status'] != 'compensation_in_progress' ||
        decoded['original_journal_path'] is! String ||
        decoded['planned_compensations'] is! List ||
        (decoded['preserved_current_database_path'] != null &&
            decoded['preserved_current_database_path'] is! String) ||
        (decoded['preserved_current_receipts_path'] != null &&
            decoded['preserved_current_receipts_path'] is! String)) {
      throw const FormatException(
          'Compensation journal changed or is invalid.');
    }

    const allowedOperations = <String>{
      'restore_preserved_current_database',
      'restore_original_database_absence',
      'restore_previous_receipt_directory',
      'restore_displaced_current_receipt_directory',
    };
    final rawOperations = decoded['planned_compensations'] as List;
    if (rawOperations.length > allowedOperations.length ||
        rawOperations.any(
          (value) => value is! String || !allowedOperations.contains(value),
        ) ||
        rawOperations.toSet().length != rawOperations.length) {
      throw const FormatException('Compensation operation list is invalid.');
    }

    final rawOriginalJournalPath = decoded['original_journal_path'] as String;
    if (!p.isAbsolute(rawOriginalJournalPath)) {
      throw const FormatException(
          'Original restore journal path must be absolute.');
    }
    final originalJournalPath = p.normalize(rawOriginalJournalPath);
    if (p.dirname(originalJournalPath) !=
            p.normalize(p.absolute(stagingRoot.path)) ||
        p.basename(originalJournalPath) !=
            'restore_commit_${item.profileId.value}.json') {
      throw const FormatException('Original restore journal path is unsafe.');
    }

    final originalJournalState = await _regularFileState(originalJournalPath);
    final databasePath = await _databasePathResolver(item.profileId);
    final liveDatabaseState = await _regularFileState(databasePath);
    final liveReceiptPath = p.join(
      documentsDirectory.path,
      'private_receipts',
      item.profileId.value,
    );
    final liveReceiptDirectoryState = await _directoryState(liveReceiptPath);

    return RestoreCompensationRecoveryReview(
      profileId: item.profileId,
      markerPath: markerPath,
      originalJournalState: originalJournalState,
      liveDatabaseState: liveDatabaseState,
      liveReceiptDirectoryState: liveReceiptDirectoryState,
      plannedCompensations: List.unmodifiable(
        rawOperations.cast<String>(),
      ),
      summary:
          'Read-only review completed. These filesystem observations do not establish which generation is valid. Authenticate the live database and every referenced receipt with the profile keys, inspect preserved artifacts separately, and require an explicit recovery decision. Keep the profile locked and preserve all artifacts.',
    );
  }

  Future<CompensationArtifactState> _regularFileState(String path) async {
    try {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type == FileSystemEntityType.file) {
        return CompensationArtifactState.present;
      }
      if (type == FileSystemEntityType.notFound) {
        return CompensationArtifactState.missing;
      }
      return CompensationArtifactState.unsafeOrUnknown;
    } on FileSystemException {
      return CompensationArtifactState.unsafeOrUnknown;
    }
  }

  Future<CompensationArtifactState> _directoryState(String path) async {
    try {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        return CompensationArtifactState.present;
      }
      if (type == FileSystemEntityType.notFound) {
        return CompensationArtifactState.missing;
      }
      return CompensationArtifactState.unsafeOrUnknown;
    } on FileSystemException {
      return CompensationArtifactState.unsafeOrUnknown;
    }
  }
}
