import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

import '../profiles/profile_id.dart';

class RestoreRollbackAuthenticationReport {
  const RestoreRollbackAuthenticationReport({
    required this.profileId,
    required this.databaseIntegrityPassed,
    required this.foreignKeyCheckPassed,
    required this.attachmentCount,
    required this.authenticatedReceiptCount,
    required this.tableCounts,
  });

  final ProfileId profileId;
  final bool databaseIntegrityPassed;
  final bool foreignKeyCheckPassed;
  final int attachmentCount;
  final int authenticatedReceiptCount;
  final Map<String, int> tableCounts;

  bool get fullyAuthenticated =>
      databaseIntegrityPassed &&
      foreignKeyCheckPassed &&
      attachmentCount == authenticatedReceiptCount;
}

/// Cryptographically validates the preserved previous-generation SQLCipher
/// database and every receipt referenced by that database.
///
/// It is read-only and never installs or deletes files. Keys must be supplied
/// by the caller after the user has authenticated the profile/recovery flow.
class RestoreRollbackCryptoAuthenticator {
  RestoreRollbackCryptoAuthenticator({
    AesGcm? receiptCipher,
    this.maximumAttachmentCount = 10000,
    this.maximumTotalEncryptedReceiptBytes = 2 * 1024 * 1024 * 1024,
  }) : _receiptCipher = receiptCipher ?? AesGcm.with256bits();

  final AesGcm _receiptCipher;

  /// Bounds database-driven receipt work even when this authenticator is
  /// called outside the rollback-readiness verifier.
  final int maximumAttachmentCount;
  final int maximumTotalEncryptedReceiptBytes;

  static const _countedTables = <String>[
    'accounts',
    'categories',
    'money_transactions',
    'budgets',
    'ledger_parties',
    'ledger_entries',
    'transaction_attachments',
    'recurring_rules',
    'audit_events',
  ];

  Future<RestoreRollbackAuthenticationReport> authenticate({
    required ProfileId expectedProfileId,
    required String rollbackDatabasePath,
    required String rollbackReceiptDirectoryPath,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) async {
    if (databaseKey.length != 32 || receiptKey.length != 32) {
      throw ArgumentError('Both profile keys must contain exactly 32 bytes.');
    }
    if (maximumAttachmentCount < 1 || maximumTotalEncryptedReceiptBytes < 28) {
      throw ArgumentError('Rollback receipt resource limits are invalid.');
    }

    final databaseFile = File(rollbackDatabasePath);
    final receiptDirectory = Directory(rollbackReceiptDirectoryPath);

    // Reject final-component symlinks and special filesystem entries before
    // opening either artifact. This is a best-effort no-follow check: Dart's
    // portable File API cannot make the check and open one atomic operation.
    final databaseType = await FileSystemEntity.type(
      databaseFile.path,
      followLinks: false,
    );
    final receiptDirectoryType = await FileSystemEntity.type(
      receiptDirectory.path,
      followLinks: false,
    );
    if (databaseType != FileSystemEntityType.file) {
      throw StateError(
          'Previous-generation SQLCipher database must be a regular file.');
    }
    if (receiptDirectoryType != FileSystemEntityType.directory) {
      throw StateError(
          'Previous-generation receipt directory must be a real directory.');
    }
    if (await databaseFile.length() == 0) {
      throw StateError('Previous-generation SQLCipher database is empty.');
    }

    final db = await cipher.openDatabase(
      databaseFile.path,
      password: base64UrlEncode(databaseKey),
      readOnly: true,
    );
    try {
      final integrity = await db.rawQuery('PRAGMA integrity_check');
      if (integrity.length != 1 || integrity.first.values.first != 'ok') {
        throw StateError(
            'Previous-generation SQLCipher integrity check failed.');
      }
      final foreignKeys = await db.rawQuery('PRAGMA foreign_key_check');
      if (foreignKeys.isNotEmpty) {
        throw StateError(
            'Previous-generation database has foreign-key violations.');
      }

      final metadata = await db.query(
        'mmm_profile_metadata',
        columns: ['profile_id'],
        limit: 1,
      );
      if (metadata.length != 1 ||
          metadata.first['profile_id'] != expectedProfileId.value) {
        throw StateError(
            'Previous-generation database belongs to another profile.');
      }

      final counts = <String, int>{};
      for (final table in _countedTables) {
        final rows =
            await db.rawQuery('SELECT COUNT(*) AS count FROM "$table"');
        if (rows.isEmpty || rows.first['count'] is! num) {
          throw StateError('Could not count rows in $table.');
        }
        counts[table] = (rows.first['count'] as num).toInt();
      }

      final countedAttachmentRows = counts['transaction_attachments']!;
      if (countedAttachmentRows > maximumAttachmentCount) {
        throw StateError(
          'Previous-generation database exceeds the attachment-count safety limit.',
        );
      }
      final attachments = await db.query(
        'transaction_attachments',
        columns: ['transaction_id', 'encrypted_relative_path'],
      );
      if (countedAttachmentRows != attachments.length) {
        throw StateError(
          'Attachment row count changed or disagrees with the counted transaction_attachments table.',
        );
      }
      var authenticated = 0;
      var totalEncryptedReceiptBytes = 0;
      final seenPaths = <String>{};
      for (final row in attachments) {
        final transactionId = row['transaction_id'];
        final relativePath = row['encrypted_relative_path'];
        if (transactionId is! String ||
            transactionId.isEmpty ||
            relativePath is! String) {
          throw StateError('Attachment metadata is malformed.');
        }
        _validateRelativePath(relativePath);
        if (!seenPaths.add(relativePath)) {
          throw StateError(
              'Duplicate receipt path is referenced by multiple attachment rows.');
        }

        final receiptFile = File(p.join(receiptDirectory.path, relativePath));
        final receiptType = await FileSystemEntity.type(
          receiptFile.path,
          followLinks: false,
        );
        if (receiptType != FileSystemEntityType.file) {
          throw StateError(
            'A previous-generation encrypted receipt is missing or is not a regular file.',
          );
        }
        await _requireReceiptPathHasRealDirectories(
          receiptDirectory,
          relativePath,
        );
        // Receipt creation is capped at 15 MiB plaintext, plus the 12-byte
        // nonce and 16-byte GCM tag. Bound the read itself as well as the
        // advertised file length to avoid allocating an attacker-sized file.
        const maximumEncryptedReceiptBytes = 15 * 1024 * 1024 + 28;
        final advertisedLength = await receiptFile.length();
        if (advertisedLength < 28 ||
            advertisedLength > maximumEncryptedReceiptBytes) {
          throw StateError(
            'A previous-generation encrypted receipt has an invalid size.',
          );
        }
        totalEncryptedReceiptBytes += advertisedLength;
        if (totalEncryptedReceiptBytes > maximumTotalEncryptedReceiptBytes) {
          throw StateError(
            'Previous-generation receipts exceed the total encrypted-size safety limit.',
          );
        }
        final handle = await receiptFile.open(mode: FileMode.read);
        late final List<int> payload;
        try {
          payload = await handle.read(maximumEncryptedReceiptBytes + 1);
        } finally {
          await handle.close();
        }
        if (payload.length != advertisedLength ||
            payload.length > maximumEncryptedReceiptBytes) {
          throw StateError(
            'A previous-generation encrypted receipt changed size during inspection.',
          );
        }

        final nonce = payload.sublist(0, 12);
        final mac = Mac(payload.sublist(payload.length - 16));
        final cipherText = payload.sublist(12, payload.length - 16);
        List<int>? clear;
        try {
          clear = await _receiptCipher.decrypt(
            SecretBox(cipherText, nonce: nonce, mac: mac),
            secretKey: SecretKey(receiptKey),
            aad: utf8.encode('${expectedProfileId.value}|$transactionId'),
          );
          authenticated++;
        } on SecretBoxAuthenticationError {
          throw StateError(
              'A previous-generation receipt failed AES-GCM authentication.');
        } finally {
          if (clear != null) {
            clear.fillRange(0, clear.length, 0);
          }
          payload.fillRange(0, payload.length, 0);
        }
      }

      return RestoreRollbackAuthenticationReport(
        profileId: expectedProfileId,
        databaseIntegrityPassed: true,
        foreignKeyCheckPassed: true,
        attachmentCount: attachments.length,
        authenticatedReceiptCount: authenticated,
        tableCounts: Map.unmodifiable(counts),
      );
    } finally {
      await db.close();
    }
  }

  /// Walk every path component without following symbolic links. Checking
  /// only the leaf file is insufficient when an intermediate transaction
  /// directory could itself be a link to data outside the receipt root.
  Future<void> _requireReceiptPathHasRealDirectories(
    Directory receiptRoot,
    String relativePath,
  ) async {
    final parts = relativePath.split(p.separator);
    var currentPath = receiptRoot.path;
    for (var index = 0; index < parts.length; index++) {
      currentPath = p.join(currentPath, parts[index]);
      final type = await FileSystemEntity.type(
        currentPath,
        followLinks: false,
      );
      final isLast = index == parts.length - 1;
      final expected =
          isLast ? FileSystemEntityType.file : FileSystemEntityType.directory;
      if (type != expected) {
        throw StateError(
          isLast
              ? 'A previous-generation encrypted receipt is missing or is not a regular file.'
              : 'A previous-generation receipt path contains a missing, linked, or non-directory parent.',
        );
      }
    }
  }

  void _validateRelativePath(String value) {
    if (value.isEmpty ||
        p.isAbsolute(value) ||
        value.contains(r'\') ||
        value.split(p.separator).any(
              (part) => part.isEmpty || part == '.' || part == '..',
            )) {
      throw StateError('Unsafe relative receipt path in rollback database.');
    }
  }
}
