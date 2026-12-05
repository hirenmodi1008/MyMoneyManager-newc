import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';
import 'restore_recovery_marker_reconciler.dart';
import 'restore_rollback_crypto_authenticator.dart';

enum CompensationGenerationKind {
  liveGeneration,
  preservedCurrentGeneration,
}

enum CompensationGenerationStatus {
  authenticated,
  authenticationFailed,
  unavailable,
}

/// Result of authenticating one complete database/receipt generation pair.
class CompensationGenerationAuthentication {
  const CompensationGenerationAuthentication({
    required this.kind,
    required this.status,
    required this.profileId,
    required this.markerDigest,
    required this.databasePath,
    required this.receiptDirectoryPath,
    required this.attachmentCount,
    required this.authenticatedReceiptCount,
    required this.tableCounts,
    required this.summary,
  });

  final CompensationGenerationKind kind;
  final ProfileId profileId;
  final String markerDigest;
  final CompensationGenerationStatus status;
  final String? databasePath;
  final String? receiptDirectoryPath;
  final int? attachmentCount;
  final int? authenticatedReceiptCount;
  final Map<String, int> tableCounts;
  final String summary;

  bool get fullyAuthenticated =>
      status == CompensationGenerationStatus.authenticated;
}

/// Read-only cryptographic inspection of live and preserved-current generation
/// candidates referenced by a compensation intent journal.
///
/// It never changes files, chooses a winning generation, clears caller-owned
/// keys, authorizes recovery execution, or unlocks a profile.
class RestoreCompensationGenerationAuthenticator {
  RestoreCompensationGenerationAuthenticator({
    required Future<String> Function(ProfileId profileId) databasePathResolver,
    RestoreRollbackCryptoAuthenticator? authenticator,
  })  : _databasePathResolver = databasePathResolver,
        _authenticator = authenticator ?? RestoreRollbackCryptoAuthenticator();

  final Future<String> Function(ProfileId profileId) _databasePathResolver;
  final RestoreRollbackCryptoAuthenticator _authenticator;

  Future<List<CompensationGenerationAuthentication>> authenticateCandidates({
    required RecoveryMarkerItem item,
    required Directory stagingRoot,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) async {
    if (databaseKey.length != 32 || receiptKey.length != 32) {
      throw ArgumentError('Both profile keys must contain exactly 32 bytes.');
    }
    if (item.status != RecoveryMarkerStatus.compensationNeedsManualReview ||
        item.profileId.value == 'unknown') {
      throw StateError('A trusted compensation-review candidate is required.');
    }

    final stagingType = await FileSystemEntity.type(
      stagingRoot.path,
      followLinks: false,
    );
    final documentsType = await FileSystemEntity.type(
      documentsDirectory.path,
      followLinks: false,
    );
    if (stagingType != FileSystemEntityType.directory ||
        documentsType != FileSystemEntityType.directory) {
      throw StateError('Recovery roots must be real directories.');
    }

    final markerPath = p.normalize(p.absolute(item.markerPath));
    if (p.dirname(markerPath) != p.normalize(p.absolute(stagingRoot.path))) {
      throw StateError('Compensation journal is outside the staging root.');
    }
    final tokenMatch = RegExp(
      '^restore_compensation_${RegExp.escape(item.profileId.value)}_([0-9]+)\\.json\$',
    ).firstMatch(p.basename(markerPath));
    if (tokenMatch == null) {
      throw StateError('Compensation journal filename is invalid.');
    }
    final token = tokenMatch.group(1)!;

    final marker = File(markerPath);
    final markerType = await FileSystemEntity.type(
      markerPath,
      followLinks: false,
    );
    if (markerType != FileSystemEntityType.file) {
      throw StateError(
          'Compensation journal is missing or is not a regular file.');
    }
    final handle = await marker.open(mode: FileMode.read);
    late final List<int> bytes;
    try {
      bytes = await handle.read(64 * 1024 + 1);
    } finally {
      await handle.close();
    }
    if (bytes.length > 64 * 1024) {
      throw const FormatException(
          'Compensation journal exceeds the 64 KiB limit.');
    }

    final markerDigest = (await Sha256().hash(bytes))
        .bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    final decoded = jsonDecode(utf8.decode(bytes));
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

    final rawOriginalJournal = decoded['original_journal_path'] as String;
    if (!p.isAbsolute(rawOriginalJournal) ||
        p.normalize(rawOriginalJournal) !=
            p.normalize(
              p.join(stagingRoot.path,
                  'restore_commit_${item.profileId.value}.json'),
            )) {
      throw const FormatException('Original restore journal path is unsafe.');
    }

    const allowedOperations = <String>{
      'restore_preserved_current_database',
      'restore_original_database_absence',
      'restore_previous_receipt_directory',
      'restore_displaced_current_receipt_directory',
    };
    final operations = decoded['planned_compensations'] as List;
    if (operations.length > allowedOperations.length ||
        operations.any(
          (value) => value is! String || !allowedOperations.contains(value),
        ) ||
        operations.toSet().length != operations.length) {
      throw const FormatException('Compensation operation list is invalid.');
    }

    final liveReceiptPath = p.join(
      documentsDirectory.path,
      'private_receipts',
      item.profileId.value,
    );
    final expectedPreservedDb = p.join(
      stagingRoot.path,
      'recovery_current_$token.db',
    );
    final expectedPreservedReceipts =
        '$liveReceiptPath.recovery-$token.displaced';

    final rawPreservedDb = decoded['preserved_current_database_path'];
    final rawPreservedReceipts = decoded['preserved_current_receipts_path'];
    if (rawPreservedDb != null &&
        (!p.isAbsolute(rawPreservedDb as String) ||
            p.normalize(rawPreservedDb) != p.normalize(expectedPreservedDb))) {
      throw const FormatException('Preserved database path is unexpected.');
    }
    if (rawPreservedReceipts != null &&
        (!p.isAbsolute(rawPreservedReceipts as String) ||
            p.normalize(rawPreservedReceipts as String) !=
                p.normalize(expectedPreservedReceipts))) {
      throw const FormatException('Preserved receipt path is unexpected.');
    }

    final liveDatabasePath = await _databasePathResolver(item.profileId);
    final results = <CompensationGenerationAuthentication>[];

    results.add(await _authenticatePair(
      kind: CompensationGenerationKind.liveGeneration,
      databasePath: liveDatabasePath,
      receiptDirectoryPath: liveReceiptPath,
      profileId: item.profileId,
      markerDigest: markerDigest,
      databaseKey: databaseKey,
      receiptKey: receiptKey,
    ));

    if (rawPreservedDb is String && rawPreservedReceipts is String) {
      results.add(await _authenticatePair(
        kind: CompensationGenerationKind.preservedCurrentGeneration,
        databasePath: expectedPreservedDb,
        receiptDirectoryPath: expectedPreservedReceipts,
        profileId: item.profileId,
        markerDigest: markerDigest,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      ));
    } else {
      results.add(CompensationGenerationAuthentication(
        kind: CompensationGenerationKind.preservedCurrentGeneration,
        profileId: item.profileId,
        markerDigest: markerDigest,
        status: CompensationGenerationStatus.unavailable,
        databasePath: rawPreservedDb is String ? expectedPreservedDb : null,
        receiptDirectoryPath:
            rawPreservedReceipts is String ? expectedPreservedReceipts : null,
        attachmentCount: null,
        authenticatedReceiptCount: null,
        tableCounts: const {},
        summary:
            'A complete preserved-current database and receipt pair was not recorded in the compensation journal. No authentication was attempted.',
      ));
    }

    return List.unmodifiable(results);
  }

  Future<CompensationGenerationAuthentication> _authenticatePair({
    required CompensationGenerationKind kind,
    required String databasePath,
    required String receiptDirectoryPath,
    required ProfileId profileId,
    required String markerDigest,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) async {
    final databaseType = await FileSystemEntity.type(
      databasePath,
      followLinks: false,
    );
    final receiptType = await FileSystemEntity.type(
      receiptDirectoryPath,
      followLinks: false,
    );
    if (databaseType != FileSystemEntityType.file ||
        receiptType != FileSystemEntityType.directory) {
      return CompensationGenerationAuthentication(
        kind: kind,
        profileId: profileId,
        markerDigest: markerDigest,
        status: CompensationGenerationStatus.unavailable,
        databasePath: databasePath,
        receiptDirectoryPath: receiptDirectoryPath,
        attachmentCount: null,
        authenticatedReceiptCount: null,
        tableCounts: const {},
        summary:
            'The database/receipt pair is missing or contains an unsafe filesystem entry. Authentication was not attempted.',
      );
    }

    try {
      final report = await _authenticator.authenticate(
        expectedProfileId: profileId,
        rollbackDatabasePath: databasePath,
        rollbackReceiptDirectoryPath: receiptDirectoryPath,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      );
      if (!report.fullyAuthenticated || report.profileId != profileId) {
        throw StateError(
            'Cryptographic authentication report is incomplete or belongs to another profile.');
      }
      return CompensationGenerationAuthentication(
        kind: kind,
        profileId: profileId,
        markerDigest: markerDigest,
        status: CompensationGenerationStatus.authenticated,
        databasePath: databasePath,
        receiptDirectoryPath: receiptDirectoryPath,
        attachmentCount: report.attachmentCount,
        authenticatedReceiptCount: report.authenticatedReceiptCount,
        tableCounts: report.tableCounts,
        summary:
            'SQLCipher integrity, foreign-key integrity, profile identity, and every referenced receipt passed authentication.',
      );
    } catch (error) {
      return CompensationGenerationAuthentication(
        kind: kind,
        profileId: profileId,
        markerDigest: markerDigest,
        status: CompensationGenerationStatus.authenticationFailed,
        databasePath: databasePath,
        receiptDirectoryPath: receiptDirectoryPath,
        attachmentCount: null,
        authenticatedReceiptCount: null,
        tableCounts: const {},
        summary:
            'Cryptographic authentication failed. Preserve all artifacts and require manual recovery review: $error',
      );
    }
  }
}
