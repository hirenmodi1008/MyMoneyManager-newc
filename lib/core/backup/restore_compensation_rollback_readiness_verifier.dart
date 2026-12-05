import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';
import 'restore_compensation_execution_approval.dart';
import 'restore_rollback_crypto_authenticator.dart';

/// Performs real read-only rollback checks against the current live generation.
/// Journal durability is deliberately reported false because the current
/// portable JSONL store only calls Dart flush(), not native fsync+directory fsync.
class RestoreCompensationRollbackReadinessVerifier {
  RestoreCompensationRollbackReadinessVerifier({
    RestoreRollbackCryptoAuthenticator? authenticator,
    this.maximumReceiptFiles = 10000,
    this.maximumTotalReceiptBytes = 2 * 1024 * 1024 * 1024,
  }) : _authenticator = authenticator ?? RestoreRollbackCryptoAuthenticator();

  final RestoreRollbackCryptoAuthenticator _authenticator;
  final int maximumReceiptFiles;
  final int maximumTotalReceiptBytes;

  Future<RollbackReadinessEvidence> verify({
    required ProfileId profileId,
    required String markerPath,
    required String expectedMarkerDigest,
    required String databasePath,
    required String receiptDirectoryPath,
    required Directory stagingRoot,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) async {
    if (databaseKey.length != 32 ||
        receiptKey.length != 32 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedMarkerDigest)) {
      throw ArgumentError('Invalid key length or marker digest.');
    }

    final marker = File(markerPath);
    final markerType =
        await FileSystemEntity.type(markerPath, followLinks: false);
    if (markerType != FileSystemEntityType.file) {
      throw StateError('Recovery marker must be a regular non-symlink file.');
    }
    if (await marker.length() > 64 * 1024) {
      throw StateError('Recovery marker exceeds the 64 KiB safety limit.');
    }
    final markerActualDigest = await _sha256File(marker);
    if (markerActualDigest != expectedMarkerDigest) {
      throw StateError('Recovery marker changed before rollback verification.');
    }

    final database = File(databasePath);
    final receiptRoot = Directory(receiptDirectoryPath);
    final databaseType =
        await FileSystemEntity.type(databasePath, followLinks: false);
    final receiptType =
        await FileSystemEntity.type(receiptDirectoryPath, followLinks: false);
    final stagingType =
        await FileSystemEntity.type(stagingRoot.path, followLinks: false);
    final documentsType = await FileSystemEntity.type(
        receiptRoot.parent.parent.path,
        followLinks: false);
    if (databaseType != FileSystemEntityType.file ||
        receiptType != FileSystemEntityType.directory ||
        stagingType != FileSystemEntityType.directory ||
        documentsType != FileSystemEntityType.directory) {
      throw StateError(
          'Rollback roots contain missing or unsafe filesystem entries.');
    }

    final databaseLength = await database.length();
    if (databaseLength <= 0) {
      throw StateError('Live database is empty.');
    }
    final databaseDigest = await _sha256File(database);
    final receiptManifest = await _receiptManifest(receiptRoot);

    final cryptoReport = await _authenticator.authenticate(
      expectedProfileId: profileId,
      rollbackDatabasePath: databasePath,
      rollbackReceiptDirectoryPath: receiptDirectoryPath,
      databaseKey: databaseKey,
      receiptKey: receiptKey,
    );
    if (!cryptoReport.fullyAuthenticated ||
        cryptoReport.profileId != profileId) {
      throw StateError(
          'Live database and receipt generation failed cryptographic authentication.');
    }

    // Recheck every fingerprint after cryptographic inspection to detect
    // ordinary concurrent changes during the verification window.
    if (await database.length() != databaseLength ||
        await _sha256File(database) != databaseDigest) {
      throw StateError(
          'Live database changed during rollback readiness verification.');
    }
    final receiptManifestAfter = await _receiptManifest(receiptRoot);
    if (receiptManifestAfter.digest != receiptManifest.digest ||
        receiptManifestAfter.fileCount != receiptManifest.fileCount) {
      throw StateError(
          'Receipt tree changed during rollback readiness verification.');
    }
    if (await _sha256File(marker) != markerActualDigest) {
      throw StateError(
          'Recovery marker changed during rollback readiness verification.');
    }

    // The roots must not be the same and staging must be outside the live
    // receipt tree. This does not claim an OS-level sandbox boundary.
    final normalizedStage = p.normalize(p.absolute(stagingRoot.path));
    final normalizedReceipt = p.normalize(p.absolute(receiptRoot.path));
    if (normalizedStage == normalizedReceipt ||
        p.isWithin(normalizedReceipt, normalizedStage) ||
        p.isWithin(normalizedStage, normalizedReceipt)) {
      throw StateError(
          'Restore staging and live receipt roots are not isolated.');
    }

    return RollbackReadinessEvidence(
      profileId: profileId,
      markerPath: markerPath,
      markerDigest: markerActualDigest,
      databaseAuthenticated: cryptoReport.databaseIntegrityPassed &&
          cryptoReport.foreignKeyCheckPassed,
      receiptsAuthenticated: cryptoReport.attachmentCount ==
          cryptoReport.authenticatedReceiptCount,
      databaseSha256: databaseDigest,
      databaseLength: databaseLength,
      receiptManifestSha256: receiptManifest.digest,
      receiptCount: receiptManifest.fileCount,
      // Fail closed until the transaction journal is written through a
      // platform adapter that guarantees file fsync and directory fsync.
      journalDurablyPersisted: false,
      stagingIsolated: true,
      summary:
          'Live SQLCipher database and all referenced receipts authenticated. Database and receipt manifest fingerprints were computed. Durable transaction-journal fsync is not yet available, so execution approval remains blocked.',
    );
  }

  Future<_ReceiptManifest> _receiptManifest(Directory root) async {
    final files = <File>[];
    final pending = <Directory>[root];
    var totalBytes = 0;
    while (pending.isNotEmpty) {
      final directory = pending.removeLast();
      await for (final entity in directory.list(followLinks: false)) {
        final type =
            await FileSystemEntity.type(entity.path, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          pending.add(Directory(entity.path));
        } else if (type == FileSystemEntityType.file) {
          files.add(File(entity.path));
          if (files.length > maximumReceiptFiles) {
            throw StateError(
                'Receipt tree exceeds the file-count safety limit.');
          }
          totalBytes += await File(entity.path).length();
          if (totalBytes > maximumTotalReceiptBytes) {
            throw StateError(
                'Receipt tree exceeds the total-size safety limit.');
          }
        } else {
          throw StateError(
              'Receipt tree contains a symlink or special filesystem entry.');
        }
      }
    }
    files.sort((a, b) => p
        .relative(a.path, from: root.path)
        .compareTo(p.relative(b.path, from: root.path)));
    final sink = Sha256().newHashSink();
    for (final file in files) {
      final relative = p.relative(file.path, from: root.path);
      final length = await file.length();
      final digest = await _sha256File(file);
      sink.add(utf8.encode('$relative\u0000$length\u0000$digest\n'));
    }
    sink.close();
    final hash = await sink.hash();
    return _ReceiptManifest(
      digest: _hex(hash.bytes),
      fileCount: files.length,
    );
  }

  Future<String> _sha256File(File file) async {
    final sink = Sha256().newHashSink();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    final hash = await sink.hash();
    return _hex(hash.bytes);
  }

  String _hex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}

class _ReceiptManifest {
  const _ReceiptManifest({required this.digest, required this.fileCount});
  final String digest;
  final int fileCount;
}
