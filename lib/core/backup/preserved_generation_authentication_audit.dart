import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:cryptography/cryptography.dart';

import '../profiles/profile_id.dart';
import 'profile_maintenance_file_lock.dart';
import 'restore_rollback_crypto_authenticator.dart';

/// Persists successful preserved-generation authentication events.
///
/// Records contain no passwords, key material, receipt contents, or absolute
/// artifact paths. The log is append-only by convention, not tamper-proof:
/// a device owner or privileged process can still alter local files.
class PreservedGenerationAuditIntegrityReport {
  const PreservedGenerationAuditIntegrityReport({
    required this.isValid,
    required this.legacyPrefixRecordCount,
    required this.chainedRecordCount,
    required this.lastRecordHash,
    required this.problem,
  });

  final bool isValid;
  final int legacyPrefixRecordCount;
  final int chainedRecordCount;
  final String? lastRecordHash;
  final String? problem;
}

/// Verifies the hash-linked portion of a local preserved-generation audit log.
///
/// Records written before hash chaining was introduced are treated as a
/// legacy prefix: their exact bytes are anchored by the first chained record,
/// but their historical authenticity cannot be established retroactively.
class PreservedGenerationAuthenticationAuditVerifier {
  final Sha256 _sha256 = Sha256();

  Future<PreservedGenerationAuditIntegrityReport> verify(File auditFile) async {
    final type = await FileSystemEntity.type(
      auditFile.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.notFound) {
      return const PreservedGenerationAuditIntegrityReport(
        isValid: true,
        legacyPrefixRecordCount: 0,
        chainedRecordCount: 0,
        lastRecordHash: null,
        problem: null,
      );
    }
    if (type != FileSystemEntityType.file) {
      return const PreservedGenerationAuditIntegrityReport(
        isValid: false,
        legacyPrefixRecordCount: 0,
        chainedRecordCount: 0,
        lastRecordHash: null,
        problem: 'Audit log is not a regular file.',
      );
    }

    final bytes = await auditFile.readAsBytes();
    try {
      if (bytes.isEmpty) {
        return const PreservedGenerationAuditIntegrityReport(
          isValid: true,
          legacyPrefixRecordCount: 0,
          chainedRecordCount: 0,
          lastRecordHash: null,
          problem: null,
        );
      }

      final text = utf8.decode(bytes, allowMalformed: false);
      if (!text.endsWith('\n')) {
        return const PreservedGenerationAuditIntegrityReport(
          isValid: false,
          legacyPrefixRecordCount: 0,
          chainedRecordCount: 0,
          lastRecordHash: null,
          problem: 'Audit log has an incomplete final line.',
        );
      }

      final lines = text.substring(0, text.length - 1).split('\n');
      final legacyBytes = StringBuffer();
      var legacyCount = 0;
      var chainedCount = 0;
      String? previousHash;
      var chainStarted = false;

      for (var index = 0; index < lines.length; index++) {
        final line = lines[index];
        if (line.isEmpty) {
          return PreservedGenerationAuditIntegrityReport(
            isValid: false,
            legacyPrefixRecordCount: legacyCount,
            chainedRecordCount: chainedCount,
            lastRecordHash: previousHash,
            problem: 'Empty audit record at line ${index + 1}.',
          );
        }

        final decoded = jsonDecode(line);
        if (decoded is! Map<String, dynamic>) {
          return PreservedGenerationAuditIntegrityReport(
            isValid: false,
            legacyPrefixRecordCount: legacyCount,
            chainedRecordCount: chainedCount,
            lastRecordHash: previousHash,
            problem: 'Audit record at line ${index + 1} is not a JSON object.',
          );
        }

        if (decoded['chain_version'] != 1) {
          if (chainStarted) {
            return PreservedGenerationAuditIntegrityReport(
              isValid: false,
              legacyPrefixRecordCount: legacyCount,
              chainedRecordCount: chainedCount,
              lastRecordHash: previousHash,
              problem:
                  'Legacy or unsupported record appears after the hash chain began.',
            );
          }
          legacyBytes.write('$line\n');
          legacyCount++;
          continue;
        }

        final claimedPrevious = decoded['previous_record_hash'];
        final claimedHash = decoded['record_hash'];
        if (claimedPrevious is! String || claimedHash is! String) {
          return PreservedGenerationAuditIntegrityReport(
            isValid: false,
            legacyPrefixRecordCount: legacyCount,
            chainedRecordCount: chainedCount,
            lastRecordHash: previousHash,
            problem: 'Hash-chain fields are missing at line ${index + 1}.',
          );
        }

        final expectedPrevious =
            previousHash ?? await _digest(utf8.encode(legacyBytes.toString()));
        if (claimedPrevious != expectedPrevious) {
          return PreservedGenerationAuditIntegrityReport(
            isValid: false,
            legacyPrefixRecordCount: legacyCount,
            chainedRecordCount: chainedCount,
            lastRecordHash: previousHash,
            problem: 'Previous-record hash mismatch at line ${index + 1}.',
          );
        }

        final unsigned = Map<String, dynamic>.from(decoded)
          ..remove('record_hash');
        final expectedHash = await _digest(utf8.encode(jsonEncode(unsigned)));
        if (claimedHash != expectedHash) {
          return PreservedGenerationAuditIntegrityReport(
            isValid: false,
            legacyPrefixRecordCount: legacyCount,
            chainedRecordCount: chainedCount,
            lastRecordHash: previousHash,
            problem: 'Record hash mismatch at line ${index + 1}.',
          );
        }

        chainStarted = true;
        previousHash = claimedHash;
        chainedCount++;
      }

      return PreservedGenerationAuditIntegrityReport(
        isValid: true,
        legacyPrefixRecordCount: legacyCount,
        chainedRecordCount: chainedCount,
        lastRecordHash: previousHash,
        problem: null,
      );
    } on FormatException catch (error) {
      return PreservedGenerationAuditIntegrityReport(
        isValid: false,
        legacyPrefixRecordCount: 0,
        chainedRecordCount: 0,
        lastRecordHash: null,
        problem: 'Audit log encoding or JSON is invalid: $error',
      );
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Future<String> _digest(List<int> bytes) async {
    final digest = await _sha256.hash(bytes);
    return digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}

class PreservedGenerationAuthenticationAudit {
  PreservedGenerationAuthenticationAudit({
    required Directory documentsDirectory,
    required Directory lockDirectory,
  })  : _documentsDirectory = documentsDirectory,
        _lockDirectory = lockDirectory;

  final Directory _documentsDirectory;
  final Directory _lockDirectory;

  Future<File> recordSuccessfulAuthentication({
    required String markerFileName,
    required ProfileId profileId,
    required DateTime authenticatedAtUtc,
    required RestoreRollbackAuthenticationReport report,
  }) async {
    if (profileId.value.isEmpty ||
        profileId.value == 'unknown' ||
        profileId.value.contains('/') ||
        profileId.value.contains(r'\') ||
        profileId.value == '.' ||
        profileId.value == '..') {
      throw ArgumentError.value(profileId.value, 'profileId');
    }
    if (report.profileId != profileId ||
        !report.fullyAuthenticated ||
        report.attachmentCount != report.authenticatedReceiptCount) {
      throw StateError(
          'Only a fully authenticated matching report can be audited.');
    }
    if (markerFileName.isEmpty ||
        p.basename(markerFileName) != markerFileName ||
        markerFileName.contains(r'\')) {
      throw ArgumentError.value(markerFileName, 'markerFileName');
    }

    final lock = await ProfileMaintenanceFileLock.acquire(
      lockDirectory: _lockDirectory,
      profileId: profileId,
    );
    try {
      final auditDirectory = Directory(
        p.join(_documentsDirectory.path, 'private_restore_audit'),
      );
      final directoryType = await FileSystemEntity.type(
        auditDirectory.path,
        followLinks: false,
      );
      if (directoryType == FileSystemEntityType.notFound) {
        await auditDirectory.create(recursive: true);
      } else if (directoryType != FileSystemEntityType.directory) {
        throw StateError(
            'Preserved-generation audit location is not a real directory.');
      }

      final auditFile = File(
        p.join(auditDirectory.path, 'profile_${profileId.value}.jsonl'),
      );
      final fileType = await FileSystemEntity.type(
        auditFile.path,
        followLinks: false,
      );
      if (fileType != FileSystemEntityType.notFound &&
          fileType != FileSystemEntityType.file) {
        throw StateError(
            'Preserved-generation audit log is not a regular file.');
      }

      final integrity = await PreservedGenerationAuthenticationAuditVerifier()
          .verify(auditFile);
      if (!integrity.isValid) {
        throw StateError(
          'Existing audit log failed integrity verification: ${integrity.problem}',
        );
      }

      final previousHash =
          integrity.lastRecordHash ?? await _digestFilePrefix(auditFile);
      final record = <String, Object?>{
        'chain_version': 1,
        'schema_version': 1,
        'event': 'preserved_generation_authentication_succeeded',
        'profile_id': profileId.value,
        'marker_file': markerFileName,
        'authenticated_at_utc': authenticatedAtUtc.toUtc().toIso8601String(),
        'database_integrity_passed': report.databaseIntegrityPassed,
        'foreign_key_check_passed': report.foreignKeyCheckPassed,
        'attachment_count': report.attachmentCount,
        'authenticated_receipt_count': report.authenticatedReceiptCount,
        'table_counts': report.tableCounts,
        'previous_record_hash': previousHash,
      };
      final recordHash = await _digest(utf8.encode(jsonEncode(record)));
      record['record_hash'] = recordHash;

      final handle = await auditFile.open(mode: FileMode.append);
      try {
        await handle.lock(FileLock.exclusive);
        await handle.writeString('${jsonEncode(record)}\n');
        await handle.flush();
        await handle.unlock();
      } finally {
        await handle.close();
      }

      final verifiedAfterAppend =
          await PreservedGenerationAuthenticationAuditVerifier()
              .verify(auditFile);
      if (!verifiedAfterAppend.isValid ||
          verifiedAfterAppend.lastRecordHash != recordHash) {
        throw StateError(
          'New audit record did not pass post-write integrity verification.',
        );
      }
      return auditFile;
    } finally {
      await lock.release();
    }
  }

  final Sha256 _sha256 = Sha256();

  Future<String> _digest(List<int> bytes) async {
    final digest = await _sha256.hash(bytes);
    return digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  Future<String> _digestFilePrefix(File file) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      return _digest(const <int>[]);
    }
    if (type != FileSystemEntityType.file) {
      throw StateError('Audit log is not a regular file.');
    }
    final bytes = await file.readAsBytes();
    try {
      return await _digest(bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }
}
