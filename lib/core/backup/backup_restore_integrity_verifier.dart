import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

import '../profiles/profile_id.dart';

/// Rejects receipt paths that could escape the staged backup directory.
void validateBackupReceiptRelativePath(String value) {
  if (value.isEmpty ||
      p.isAbsolute(value) ||
      value.contains(r'\') ||
      value.split(p.separator).any(
            (part) => part.isEmpty || part == '.' || part == '..',
          )) {
    throw StateError('Database contains an unsafe receipt path.');
  }
}

/// Confirms that one staged encrypted receipt exists and authenticates for
/// the expected profile and transaction without retaining plaintext.
Future<void> verifyEncryptedBackupReceiptFile({
  required Directory stagingDirectory,
  required String relativePath,
  required ProfileId expectedProfileId,
  required String transactionId,
  required List<int> receiptKey,
}) async {
  if (receiptKey.length != 32) {
    throw ArgumentError('Receipt key must be 256 bits.');
  }
  validateBackupReceiptRelativePath(relativePath);
  final receipt = File(p.join(stagingDirectory.path, relativePath));
  if (!await receipt.exists()) {
    throw StateError('A referenced encrypted receipt is missing.');
  }
  final payload = await receipt.readAsBytes();
  if (payload.length < 28) {
    throw StateError('An encrypted receipt is truncated.');
  }

  final nonce = payload.sublist(0, 12);
  final mac = Mac(payload.sublist(payload.length - 16));
  final cipherText = payload.sublist(12, payload.length - 16);
  try {
    final clear = await AesGcm.with256bits().decrypt(
      SecretBox(cipherText, nonce: nonce, mac: mac),
      secretKey: SecretKey(receiptKey),
      aad: utf8.encode('${expectedProfileId.value}|$transactionId'),
    );
    clear.fillRange(0, clear.length, 0);
  } on SecretBoxAuthenticationError {
    throw StateError('An encrypted receipt failed authentication.');
  }
}

class BackupRestoreIntegrityReport {
  const BackupRestoreIntegrityReport({
    required this.profileId,
    required this.tableCounts,
    required this.attachmentCount,
    required this.verifiedAttachmentCount,
  });

  final ProfileId profileId;
  final Map<String, int> tableCounts;
  final int attachmentCount;
  final int verifiedAttachmentCount;
}

/// Read-only validation of a staged SQLCipher profile and its encrypted
/// receipt files. Must run after outer backup authentication and staging.
class BackupRestoreIntegrityVerifier {
  static const _tables = <String>[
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

  Future<BackupRestoreIntegrityReport> verify({
    required Directory stagingDirectory,
    required ProfileId expectedProfileId,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) async {
    if (databaseKey.length != 32 || receiptKey.length != 32) {
      throw ArgumentError('Database and receipt keys must both be 256 bits.');
    }
    final dbFile = File(p.join(stagingDirectory.path, 'profile.db'));
    if (!await dbFile.exists() || await dbFile.length() == 0) {
      throw StateError('Staged SQLCipher database is missing or empty.');
    }

    final db = await cipher.openDatabase(
      dbFile.path,
      password: base64UrlEncode(databaseKey),
      readOnly: true,
    );
    try {
      final integrity = await db.rawQuery('PRAGMA integrity_check');
      if (integrity.length != 1 || integrity.first.values.first != 'ok') {
        throw StateError('Staged SQLCipher database integrity check failed.');
      }
      final foreignKeys = await db.rawQuery('PRAGMA foreign_key_check');
      if (foreignKeys.isNotEmpty) {
        throw StateError('Staged database contains foreign-key violations.');
      }
      final metadata = await db.query(
        'mmm_profile_metadata',
        columns: ['profile_id'],
        limit: 1,
      );
      if (metadata.length != 1 ||
          metadata.first['profile_id'] != expectedProfileId.value) {
        throw StateError('Staged database profile ID does not match.');
      }

      final counts = <String, int>{};
      for (final table in _tables) {
        final rows =
            await db.rawQuery('SELECT COUNT(*) AS count FROM "$table"');
        counts[table] = (rows.first['count'] as num).toInt();
      }

      final attachments = await db.query(
        'transaction_attachments',
        columns: [
          'id',
          'transaction_id',
          'encrypted_relative_path',
        ],
      );
      for (final row in attachments) {
        final transactionId = row['transaction_id'] as String;
        final relativePath = row['encrypted_relative_path'] as String;
        await verifyEncryptedBackupReceiptFile(
          stagingDirectory: stagingDirectory,
          relativePath: relativePath,
          expectedProfileId: expectedProfileId,
          transactionId: transactionId,
          receiptKey: receiptKey,
        );
      }

      return BackupRestoreIntegrityReport(
        profileId: expectedProfileId,
        tableCounts: Map.unmodifiable(counts),
        attachmentCount: attachments.length,
        verifiedAttachmentCount: attachments.length,
      );
    } finally {
      await db.close();
    }
  }
}
