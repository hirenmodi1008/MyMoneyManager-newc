import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/profile_database.dart';
import '../../../core/profiles/profile_id.dart';

class EncryptedAttachmentRecord {
  const EncryptedAttachmentRecord({
    required this.id,
    required this.transactionId,
    required this.relativePath,
    required this.mediaType,
    required this.createdAt,
  });
  final String id;
  final String transactionId;
  final String relativePath;
  final String mediaType;
  final String createdAt;
}

abstract interface class ReceiptKeyStorage {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String value});
}

class FlutterSecureReceiptKeyStorage implements ReceiptKeyStorage {
  FlutterSecureReceiptKeyStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String value}) =>
      _storage.write(key: key, value: value);
}

class EncryptedAttachmentService {
  EncryptedAttachmentService({
    required this.profileId,
    this.database,
    FlutterSecureStorage? secureStorage,
    ReceiptKeyStorage? keyStorage,
  }) : _storage = keyStorage ?? FlutterSecureReceiptKeyStorage(secureStorage);

  final ProfileId profileId;

  /// Null is allowed only for key-envelope installation before the database
  /// has been restored. Database and receipt-file operations require a handle.
  final ProfileDatabaseHandle? database;
  final ReceiptKeyStorage _storage;
  final AesGcm _cipher = AesGcm.with256bits();

  void _guard() {
    final handle = database;
    if (handle == null || handle.ownerProfileId != profileId) {
      throw StateError(
          'Database/profile mismatch. Refusing attachment access.');
    }
  }

  String get _keyName => 'mmm_attachment_key_${profileId.value}';

  /// Checks that a locally stored receipt key can be read and is exactly
  /// 256 bits. This does not expose the key bytes to the caller.
  Future<bool> hasValidStoredKey() async {
    final encoded = await _storage.read(key: _keyName);
    if (encoded == null) return false;
    final bytes = _decode(encoded);
    try {
      if (bytes.length != 32) {
        throw StateError('Stored receipt encryption key is invalid.');
      }
      return true;
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  /// Returns a transient copy of the installed receipt key for authenticated
  /// backup verification and restore. The caller MUST clear the returned bytes.
  Future<List<int>> readStoredKeyForRestore() async {
    final encoded = await _storage.read(key: _keyName);
    if (encoded == null) {
      throw StateError(
          'No installed receipt encryption key exists for this profile.');
    }
    final bytes = _decode(encoded);
    if (bytes.length != 32) {
      bytes.fillRange(0, bytes.length, 0);
      throw StateError('Stored receipt encryption key is invalid.');
    }
    return bytes;
  }

  Future<SecretKey> _getKey() async {
    _guard();
    var encoded = await _storage.read(key: _keyName);
    if (encoded == null) {
      final random = Random.secure();
      final generatedBytes = List<int>.generate(32, (_) => random.nextInt(256));
      try {
        encoded = _encode(generatedBytes);
        await _storage.write(key: _keyName, value: encoded);
      } finally {
        generatedBytes.fillRange(0, generatedBytes.length, 0);
      }
      encoded = await _storage.read(key: _keyName);
    }
    if (encoded == null) {
      throw StateError('Could not access attachment encryption key.');
    }
    final keyBytes = _decode(encoded);
    if (keyBytes.length != 32) {
      keyBytes.fillRange(0, keyBytes.length, 0);
      throw StateError('Attachment encryption key is invalid.');
    }
    try {
      // SecretKey owns the key material needed by the cryptography operation.
      // Clear this decoded working buffer once the SecretKey is constructed.
      return SecretKey(keyBytes);
    } finally {
      keyBytes.fillRange(0, keyBytes.length, 0);
    }
  }

  String _encode(List<int> bytes) => base64UrlNoPadding(bytes);

  /// A 32-byte key has exactly 43 unpadded base64url characters.
  /// Validate the encoded representation before allocating decoded bytes.
  List<int> _decode(String value) {
    if (value.length != 43 || !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(value)) {
      throw const FormatException(
          'Stored receipt encryption key encoding is invalid.');
    }
    final bytes = base64Url.decode('$value=');
    if (bytes.length != 32) {
      bytes.fillRange(0, bytes.length, 0);
      throw const FormatException(
          'Stored receipt encryption key must contain 256 bits.');
    }
    return bytes;
  }

  Future<List<Map<String, Object?>>> list(String transactionId) async {
    _guard();
    return database!.query(
      'transaction_attachments',
      where: 'transaction_id = ?',
      whereArgs: [transactionId],
      orderBy: 'created_at DESC',
    );
  }

  /// Creates a portable, authenticated envelope for this profile's receipt key.
  ///
  /// The caller must verify [verifiedMasterPassword] before calling this method.
  /// The envelope is a prerequisite for backup portability, not a complete backup.
  Future<String> exportPortableKeyEnvelope({
    required String verifiedMasterPassword,
  }) async {
    _guard();
    _requireBoundedMasterPassword(verifiedMasterPassword);
    List<int>? keyBytes;
    List<int>? passwordBytes;
    List<int>? salt;
    List<int>? nonce;
    List<int>? aad;
    List<int>? cipherText;
    List<int>? macBytes;
    List<int>? envelopeJsonBytes;
    try {
      // Enter the cleanup scope before acquiring or extracting key material.
      keyBytes = await (await _getKey()).extractBytes();
      passwordBytes = utf8.encode(verifiedMasterPassword);
      const iterations = 310000;
      salt = _randomBytes(32);
      nonce = _randomBytes(12);
      final pbkdf2 = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      );
      final base = await pbkdf2.deriveKey(
        secretKey: SecretKey(passwordBytes),
        nonce: salt,
      );
      final wrappingKey = await Hkdf(
        hmac: Hmac.sha256(),
        outputLength: 32,
      ).deriveKey(
        secretKey: base,
        nonce: const [],
        info: utf8.encode('MyMoneyManager/receipt-key-wrap/v1'),
      );
      aad = utf8.encode('MMM|receipt-key|v1|${profileId.value}');
      final box = await _cipher.encrypt(
        keyBytes,
        secretKey: wrappingKey,
        nonce: nonce,
        aad: aad,
      );
      cipherText = box.cipherText;
      macBytes = box.mac.bytes;
      envelopeJsonBytes = utf8.encode(jsonEncode({
        'v': 1,
        'profile': profileId.value,
        'kdf': 'pbkdf2-hmac-sha256',
        'iterations': iterations,
        'salt': base64Url.encode(salt),
        'nonce': base64Url.encode(nonce),
        'ciphertext': base64Url.encode(cipherText),
        'mac': base64Url.encode(macBytes),
      }));
      return base64Url.encode(envelopeJsonBytes);
    } finally {
      keyBytes?.fillRange(0, keyBytes.length, 0);
      passwordBytes?.fillRange(0, passwordBytes.length, 0);
      salt?.fillRange(0, salt.length, 0);
      nonce?.fillRange(0, nonce.length, 0);
      aad?.fillRange(0, aad.length, 0);
      cipherText?.fillRange(0, cipherText.length, 0);
      macBytes?.fillRange(0, macBytes.length, 0);
      envelopeJsonBytes?.fillRange(0, envelopeJsonBytes.length, 0);
    }
  }

  /// Decrypts and authenticates a portable receipt-key envelope without
  /// persisting it. The caller owns the returned mutable key buffer and MUST
  /// clear it after validation.
  Future<List<int>> decryptPortableKeyEnvelope({
    required String envelope,
    required String verifiedMasterPassword,
  }) async {
    _requireBoundedReceiptKeyEnvelope(envelope);
    _requireBoundedMasterPassword(verifiedMasterPassword);
    final passwordBytes = utf8.encode(verifiedMasterPassword);
    Uint8List? envelopeBytes;
    Uint8List? salt;
    Uint8List? nonce;
    Uint8List? cipherText;
    Uint8List? mac;
    List<int>? clear;
    List<int>? hkdfInfo;
    List<int>? aad;
    try {
      envelopeBytes = base64Url.decode(envelope);
      final decoded = jsonDecode(utf8.decode(envelopeBytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['v'] != 1 ||
          decoded['profile'] != profileId.value ||
          decoded['kdf'] != 'pbkdf2-hmac-sha256' ||
          decoded['iterations'] != 310000 ||
          decoded['salt'] is! String ||
          decoded['nonce'] is! String ||
          decoded['ciphertext'] is! String ||
          decoded['mac'] is! String) {
        throw const FormatException(
            'Invalid or incompatible receipt key envelope.');
      }
      salt = base64Url.decode(decoded['salt'] as String);
      nonce = base64Url.decode(decoded['nonce'] as String);
      cipherText = base64Url.decode(decoded['ciphertext'] as String);
      mac = base64Url.decode(decoded['mac'] as String);
      if (salt.length != 32 ||
          nonce.length != 12 ||
          cipherText.length != 32 ||
          mac.length != 16) {
        throw const FormatException('Invalid receipt key envelope lengths.');
      }
      final base = await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 310000,
        bits: 256,
      ).deriveKey(
        secretKey: SecretKey(passwordBytes),
        nonce: salt,
      );
      hkdfInfo = utf8.encode('MyMoneyManager/receipt-key-wrap/v1');
      final wrappingKey = await Hkdf(
        hmac: Hmac.sha256(),
        outputLength: 32,
      ).deriveKey(
        secretKey: base,
        nonce: const [],
        info: hkdfInfo,
      );
      aad = utf8.encode('MMM|receipt-key|v1|${profileId.value}');
      clear = await _cipher.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: wrappingKey,
        aad: aad,
      );
      if (clear.length != 32) {
        throw const FormatException('Invalid receipt key length.');
      }
      return List<int>.from(clear);
    } on SecretBoxAuthenticationError {
      throw StateError(
          'Password is incorrect or receipt key envelope was modified.');
    } on FormatException {
      rethrow;
    } finally {
      passwordBytes.fillRange(0, passwordBytes.length, 0);
      envelopeBytes?.fillRange(0, envelopeBytes.length, 0);
      salt?.fillRange(0, salt.length, 0);
      nonce?.fillRange(0, nonce.length, 0);
      cipherText?.fillRange(0, cipherText.length, 0);
      mac?.fillRange(0, mac.length, 0);
      clear?.fillRange(0, clear.length, 0);
      hkdfInfo?.fillRange(0, hkdfInfo.length, 0);
      aad?.fillRange(0, aad.length, 0);
    }
  }

  /// Restores a receipt key only when no key exists for this profile.
  /// Wrong passwords, tampering, and cross-profile envelopes are rejected.
  Future<void> importPortableKeyEnvelope({
    required String envelope,
    required String verifiedMasterPassword,
  }) async {
    if (await _storage.read(key: _keyName) != null) {
      throw StateError(
          'A receipt key already exists. Refusing to overwrite it.');
    }
    final clear = await decryptPortableKeyEnvelope(
      envelope: envelope,
      verifiedMasterPassword: verifiedMasterPassword,
    );
    try {
      await _storage.write(key: _keyName, value: _encode(clear));
    } finally {
      clear.fillRange(0, clear.length, 0);
    }
  }

  /// Wraps this profile's receipt key directly with the user's 256-bit
  /// offline recovery key. The recovery key is never stored by this service.
  Future<String> exportRecoveryKeyProtectedEnvelope({
    required String recoveryKey,
  }) async {
    _guard();
    final recoveryBytes = _decodeRecoveryKey(recoveryKey);
    List<int>? receiptBytes;
    List<int>? nonce;
    List<int>? aad;
    List<int>? cipherText;
    List<int>? macBytes;
    List<int>? envelopeJsonBytes;
    try {
      // Acquire the installed key only after entering the cleanup scope. If
      // secure-storage access or key extraction fails, recoveryBytes are still
      // cleared by the finally block below.
      receiptBytes = await (await _getKey()).extractBytes();
      nonce = _randomBytes(12);
      aad = utf8.encode('MMM|receipt-recovery|v1|${profileId.value}');
      final box = await _cipher.encrypt(
        receiptBytes,
        secretKey: SecretKey(recoveryBytes),
        nonce: nonce,
        aad: aad,
      );
      // Keep references to the temporary output buffers so they can be
      // cleared after their encoded representation has been constructed.
      cipherText = box.cipherText;
      macBytes = box.mac.bytes;
      envelopeJsonBytes = utf8.encode(jsonEncode({
        'v': 1,
        'profile': profileId.value,
        'protection': 'offline-recovery-key',
        'nonce': base64Url.encode(nonce),
        'ciphertext': base64Url.encode(cipherText),
        'mac': base64Url.encode(macBytes),
      }));
      return base64Url.encode(envelopeJsonBytes);
    } finally {
      receiptBytes?.fillRange(0, receiptBytes.length, 0);
      nonce?.fillRange(0, nonce.length, 0);
      aad?.fillRange(0, aad.length, 0);
      cipherText?.fillRange(0, cipherText.length, 0);
      macBytes?.fillRange(0, macBytes.length, 0);
      envelopeJsonBytes?.fillRange(0, envelopeJsonBytes.length, 0);
      recoveryBytes.fillRange(0, recoveryBytes.length, 0);
    }
  }

  /// Imports a recovery-key-protected receipt key without replacing an
  /// existing local key. The profile identifier is authenticated as AAD.
  Future<void> importRecoveryKeyProtectedEnvelope({
    required String envelope,
    required String recoveryKey,
  }) async {
    _requireBoundedReceiptKeyEnvelope(envelope);
    if (await _storage.read(key: _keyName) != null) {
      throw StateError(
          'A receipt key already exists. Refusing to overwrite it.');
    }
    final recoveryBytes = _decodeRecoveryKey(recoveryKey);
    List<int>? clear;
    Uint8List? envelopeBytes;
    Uint8List? nonce;
    Uint8List? cipherText;
    Uint8List? mac;
    List<int>? aad;
    try {
      envelopeBytes = base64Url.decode(envelope);
      final decoded = jsonDecode(utf8.decode(envelopeBytes));
      if (decoded is! Map<String, dynamic> ||
          decoded['v'] != 1 ||
          decoded['profile'] != profileId.value ||
          decoded['protection'] != 'offline-recovery-key' ||
          decoded['nonce'] is! String ||
          decoded['ciphertext'] is! String ||
          decoded['mac'] is! String) {
        throw const FormatException(
            'Invalid or incompatible recovery-key receipt envelope.');
      }
      nonce = base64Url.decode(decoded['nonce'] as String);
      cipherText = base64Url.decode(decoded['ciphertext'] as String);
      mac = base64Url.decode(decoded['mac'] as String);
      if (nonce.length != 12 || cipherText.length != 32 || mac.length != 16) {
        throw const FormatException(
            'Invalid recovery-key receipt envelope lengths.');
      }
      aad = utf8.encode('MMM|receipt-recovery|v1|${profileId.value}');
      clear = await _cipher.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: SecretKey(recoveryBytes),
        aad: aad,
      );
      if (clear.length != 32) {
        throw const FormatException('Invalid receipt key length.');
      }
      await _storage.write(key: _keyName, value: _encode(clear));
    } on SecretBoxAuthenticationError {
      throw StateError(
          'Recovery key is incorrect or receipt envelope was modified.');
    } finally {
      recoveryBytes.fillRange(0, recoveryBytes.length, 0);
      clear?.fillRange(0, clear.length, 0);
      envelopeBytes?.fillRange(0, envelopeBytes.length, 0);
      nonce?.fillRange(0, nonce.length, 0);
      cipherText?.fillRange(0, cipherText.length, 0);
      mac?.fillRange(0, mac.length, 0);
      aad?.fillRange(0, aad.length, 0);
    }
  }

  List<int> _decodeRecoveryKey(String value) {
    final normalized = value.trim();
    if (normalized.length != 43 ||
        !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(normalized)) {
      throw const FormatException('Recovery key format is invalid.');
    }
    late final List<int> decoded;
    try {
      decoded = base64Url.decode('$normalized=');
    } on FormatException {
      throw const FormatException('Recovery key format is invalid.');
    }
    if (decoded.length != 32) {
      decoded.fillRange(0, decoded.length, 0);
      throw const FormatException('Recovery key must contain 256 bits.');
    }
    return decoded;
  }

  Future<void> add({
    required String transactionId,
    required String sourcePath,
    required String fileName,
    required String mediaType,
  }) async {
    _guard();
    final transaction = await database!.query(
      'money_transactions',
      columns: ['id'],
      where: 'id = ? AND is_deleted = 0',
      whereArgs: [transactionId],
      limit: 1,
    );
    if (transaction.isEmpty) throw StateError('Active transaction not found.');
    final source = File(sourcePath);
    if (!await source.exists())
      throw StateError('Selected receipt file is unavailable.');
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(transactionId)) {
      throw ArgumentError(
          'Transaction identifier is invalid for receipt storage.');
    }
    final plain = await _readBoundedSourceFile(source);
    List<int>? nonce;
    List<int>? aad;
    List<int>? encryptedBytes;
    List<int>? macBytes;
    late final Uint8List payload;
    try {
      // Generate the nonce inside the protected region so even a random-source
      // failure cannot bypass cleanup of the already-read plaintext.
      nonce = _randomBytes(12);
      aad = utf8Bytes('${profileId.value}|$transactionId');
      final box = await _cipher.encrypt(
        plain,
        secretKey: await _getKey(),
        nonce: nonce,
        aad: aad,
      );
      // The cipher returns separate temporary ciphertext and tag buffers.
      // Copy them into the persisted payload, then clear those intermediates.
      encryptedBytes = box.cipherText;
      macBytes = box.mac.bytes;
      payload = _composeReceiptPayload(
        nonce: nonce,
        cipherText: encryptedBytes,
        mac: macBytes,
      );
    } finally {
      plain.fillRange(0, plain.length, 0);
      nonce?.fillRange(0, nonce.length, 0);
      aad?.fillRange(0, aad.length, 0);
      encryptedBytes?.fillRange(0, encryptedBytes.length, 0);
      macBytes?.fillRange(0, macBytes.length, 0);
    }
    try {
      final root = await getApplicationDocumentsDirectory();
      if (await FileSystemEntity.type(root.path, followLinks: false) !=
          FileSystemEntityType.directory) {
        throw StateError('Application documents root is not a real directory.');
      }
      final receiptRoot = p.join(root.path, 'private_receipts');
      final profileRoot = p.join(receiptRoot, profileId.value);
      final transactionRoot = p.join(profileRoot, transactionId);
      await _ensureRealReceiptDirectory(receiptRoot);
      await _ensureRealReceiptDirectory(profileRoot);
      await _ensureRealReceiptDirectory(transactionRoot);
      final relative = p.join(
        'private_receipts',
        profileId.value,
        transactionId,
        '${_randomId()}.enc',
      );
      final destination = File(p.join(transactionRoot, p.basename(relative)));
      if (await FileSystemEntity.type(destination.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw StateError('Receipt destination already exists.');
      }
      // Prepare all fallible metadata before creating the destination file.
      // In particular, secure-random ID generation must not fail after a
      // successful write but before the database cleanup handler is entered.
      final id = _randomId();
      final createdAt = DateTime.now().toUtc().toIso8601String();
      try {
        await destination.writeAsBytes(payload, flush: true);
      } catch (_) {
        // A failed write may leave a partial regular file at the destination.
        await _bestEffortDeleteReceiptFile(destination);
        rethrow;
      }
      try {
        // The attachment row and its audit event are one logical operation.
        // If either insert fails, the database transaction rolls both back.
        await database!.transaction((txn) async {
          // The transaction may have been soft-deleted while the receipt was
          // being read and encrypted. Recheck its active state inside the same
          // database transaction as the attachment and audit inserts.
          final activeTransaction = await txn.query(
            'money_transactions',
            columns: ['id'],
            where: 'id = ? AND is_deleted = 0',
            whereArgs: [transactionId],
            limit: 1,
          );
          if (activeTransaction.isEmpty) {
            throw StateError('Active transaction no longer exists.');
          }
          await txn.insert('transaction_attachments', {
            'id': id,
            'transaction_id': transactionId,
            'encrypted_relative_path': relative,
            'media_type': mediaType,
            'created_at': createdAt,
          });
          await txn.insert('audit_events', {
            'id': 'attachment_$id',
            'entity_type': 'transaction_attachment',
            'entity_id': id,
            'action': 'added',
            'occurred_at': createdAt,
            'details_json': null,
          });
        });
      } catch (_) {
        // A failed transaction leaves no attachment row, so remove its file.
        await _bestEffortDeleteReceiptFile(destination);
        rethrow;
      }
    } finally {
      // Keep the encrypted payload only for the duration of storage and DB work.
      payload.fillRange(0, payload.length, 0);
    }
  }

  Future<Uint8List> read(String attachmentId, String transactionId) async {
    _guard();
    final rows = await database!.query(
      'transaction_attachments',
      where: 'id = ? AND transaction_id = ?',
      whereArgs: [attachmentId, transactionId],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Receipt not found.');
    final root = await getApplicationDocumentsDirectory();
    final file = await _resolveReceiptFile(
      root: root,
      relativePath: rows.first['encrypted_relative_path'] as String,
      transactionId: transactionId,
      requireLeaf: true,
    );
    final payload = await _readBoundedReceiptPayload(file);
    Uint8List? nonce;
    Uint8List? cipherText;
    Uint8List? macBytes;
    List<int>? aad;
    try {
      if (payload.length < 28)
        throw StateError('Encrypted receipt is damaged.');
      nonce = payload.sublist(0, 12);
      macBytes = payload.sublist(payload.length - 16);
      cipherText = payload.sublist(12, payload.length - 16);
      aad = utf8Bytes('${profileId.value}|$transactionId');
      final clear = await _cipher.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: await _getKey(),
        aad: aad,
      );
      try {
        return Uint8List.fromList(clear);
      } finally {
        clear.fillRange(0, clear.length, 0);
      }
    } finally {
      // These are temporary copies owned by this method. The caller receives
      // only the separately allocated plaintext copy above.
      payload.fillRange(0, payload.length, 0);
      nonce?.fillRange(0, nonce.length, 0);
      cipherText?.fillRange(0, cipherText.length, 0);
      macBytes?.fillRange(0, macBytes.length, 0);
      aad?.fillRange(0, aad.length, 0);
    }
  }

  Future<void> remove(String attachmentId) async {
    _guard();
    final rows = await database!.query(
      'transaction_attachments',
      where: 'id = ?',
      whereArgs: [attachmentId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final relative = rows.first['encrypted_relative_path'] as String;
    final transactionId = rows.first['transaction_id'] as String;
    final root = await getApplicationDocumentsDirectory();
    final file = await _resolveReceiptFile(
      root: root,
      relativePath: relative,
      transactionId: transactionId,
      requireLeaf: false,
    );
    final removedAt = DateTime.now().toUtc().toIso8601String();
    final removed = await database!.transaction((txn) async {
      // Revalidate the preflight row inside the transaction. If another
      // operation changed its transaction or path after filesystem validation,
      // do not delete the newer row or its newly referenced receipt file.
      final deletedCount = await txn.delete(
        'transaction_attachments',
        where: 'id = ? AND transaction_id = ? AND encrypted_relative_path = ?',
        whereArgs: [attachmentId, transactionId, relative],
      );
      if (deletedCount == 0) return false;
      await txn.insert('audit_events', {
        'id':
            'attachment_${attachmentId}_removed_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction_attachment',
        'entity_id': attachmentId,
        'action': 'removed',
        'occurred_at': removedAt,
        'details_json': null,
      });
      return true;
    });
    if (!removed) return;
    // File deletion follows the committed DB transaction. A failed cleanup can
    // leave an inaccessible orphan file, but cannot leave a dangling DB row or
    // roll back the audit event. Cleanup is deliberately best-effort.
    await _bestEffortDeleteReceiptFile(file);
  }

  /// Best-effort cleanup for a receipt file created by a failed write or DB step.
  /// Revalidates the canonical profile path and every parent directory without
  /// following links immediately before checking and deleting the leaf.
  Future<void> _bestEffortDeleteReceiptFile(File file) async {
    try {
      final root = await getApplicationDocumentsDirectory();
      final relative = p.relative(file.path, from: root.path);
      final parts = p.split(relative);
      if (parts.length != 4) return;
      final validated = await _resolveReceiptFile(
        root: root,
        relativePath: relative,
        transactionId: parts[2],
        requireLeaf: false,
      );
      if (validated.path != file.path) return;
      if (await FileSystemEntity.type(validated.path, followLinks: false) ==
          FileSystemEntityType.file) {
        await validated.delete();
      }
    } catch (_) {
      // Preserve the original write/database error; cleanup is best-effort.
    }
  }

  /// Combines the nonce, ciphertext, and authentication tag without creating
  /// an additional growable List copy of the encrypted receipt payload.
  /// If assembly fails, clear the partially populated output buffer.
  Uint8List _composeReceiptPayload({
    required List<int> nonce,
    required List<int> cipherText,
    required List<int> mac,
  }) {
    final payload = Uint8List(nonce.length + cipherText.length + mac.length);
    try {
      var offset = 0;
      payload.setRange(offset, offset + nonce.length, nonce);
      offset += nonce.length;
      payload.setRange(offset, offset + cipherText.length, cipherText);
      offset += cipherText.length;
      payload.setRange(offset, offset + mac.length, mac);
      return payload;
    } catch (_) {
      payload.fillRange(0, payload.length, 0);
      rethrow;
    }
  }

  Future<void> _ensureRealReceiptDirectory(String path) async {
    var type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      await Directory(path).create();
      type = await FileSystemEntity.type(path, followLinks: false);
    }
    if (type != FileSystemEntityType.directory) {
      throw StateError('Receipt storage path is not a real directory.');
    }
  }

  /// Reads a selected source file without trusting its earlier length check.
  Future<Uint8List> _readBoundedSourceFile(File source) async {
    const maximumPlaintextBytes = 15 * 1024 * 1024;
    final advertisedLength = await source.length();
    if (advertisedLength <= 0 || advertisedLength > maximumPlaintextBytes) {
      throw ArgumentError('Choose a file smaller than 15 MB.');
    }
    final handle = await source.open(mode: FileMode.read);
    try {
      final bytes = await handle.read(maximumPlaintextBytes + 1);
      try {
        if (bytes.length != advertisedLength ||
            bytes.isEmpty ||
            bytes.length > maximumPlaintextBytes) {
          throw StateError(
              'Selected receipt changed or exceeds the size limit.');
        }
        return Uint8List.fromList(bytes);
      } finally {
        // The returned copy belongs to the caller; clear this temporary read buffer.
        bytes.fillRange(0, bytes.length, 0);
      }
    } finally {
      await handle.close();
    }
  }

  /// Resolves only this profile's canonical receipt layout. Every directory
  /// component is checked without following links before file access.
  Future<File> _resolveReceiptFile({
    required Directory root,
    required String relativePath,
    required String transactionId,
    required bool requireLeaf,
  }) async {
    final parts = p.split(relativePath);
    if (p.isAbsolute(relativePath) ||
        p.normalize(relativePath) != relativePath ||
        parts.length != 4 ||
        parts[0] != 'private_receipts' ||
        parts[1] != profileId.value ||
        parts[2] != transactionId ||
        parts[3].isEmpty ||
        !parts[3].endsWith('.enc') ||
        parts.any((part) => part == '.' || part == '..' || part.isEmpty)) {
      throw StateError(
          'Receipt path is invalid for this profile and transaction.');
    }
    if (await FileSystemEntity.type(root.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw StateError('Receipt storage root is not a real directory.');
    }
    var current = root.path;
    for (final component in parts.take(3)) {
      current = p.join(current, component);
      if (await FileSystemEntity.type(current, followLinks: false) !=
          FileSystemEntityType.directory) {
        throw StateError(
            'Receipt storage contains an unsafe directory component.');
      }
    }
    final file = File(p.join(current, parts[3]));
    final leafType = await FileSystemEntity.type(file.path, followLinks: false);
    if (requireLeaf && leafType != FileSystemEntityType.file) {
      throw StateError(
          'Encrypted receipt is unavailable or is not a regular file.');
    }
    if (!requireLeaf &&
        leafType != FileSystemEntityType.notFound &&
        leafType != FileSystemEntityType.file) {
      throw StateError('Receipt path does not identify a regular file.');
    }
    return file;
  }

  /// Reads at most the encrypted 15 MiB receipt limit plus nonce and tag.
  Future<Uint8List> _readBoundedReceiptPayload(File file) async {
    const maximumPayloadBytes = 15 * 1024 * 1024 + 28;
    final advertisedLength = await file.length();
    if (advertisedLength < 28 || advertisedLength > maximumPayloadBytes) {
      throw StateError('Encrypted receipt size is invalid.');
    }
    final handle = await file.open(mode: FileMode.read);
    try {
      final payload = await handle.read(maximumPayloadBytes + 1);
      try {
        if (payload.length != advertisedLength ||
            payload.length > maximumPayloadBytes) {
          throw StateError(
              'Encrypted receipt size changed or exceeds the limit.');
        }
        return Uint8List.fromList(payload);
      } finally {
        // The returned copy belongs to the caller; clear this temporary read buffer.
        payload.fillRange(0, payload.length, 0);
      }
    } finally {
      await handle.close();
    }
  }

  List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  String _randomId() =>
      _randomBytes(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  List<int> utf8Bytes(String value) => value.codeUnits;
  String base64UrlNoPadding(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');
}

/// Authenticates a portable receipt-key envelope and returns its 256-bit key
/// for an in-memory verification operation. It does not write secure storage.
/// Bounds password input before UTF-8 allocation and PBKDF2 processing.
/// 1,024 UTF-16 code units allow up to 4,096 UTF-8 bytes.
void _requireBoundedMasterPassword(String password) {
  if (password.isEmpty) {
    throw ArgumentError('A verified master password is required.');
  }
  if (password.length > 1024) {
    throw ArgumentError('Master password exceeds the supported length.');
  }
}

/// Rejects oversized encoded key envelopes before base64/JSON allocation.
void _requireBoundedReceiptKeyEnvelope(String envelope) {
  const maximumEncodedEnvelopeCharacters = 4096;
  if (envelope.isEmpty || envelope.length > maximumEncodedEnvelopeCharacters) {
    throw const FormatException('Receipt key envelope size is invalid.');
  }
}

Future<List<int>> decryptPortableReceiptKeyEnvelope({
  required ProfileId profileId,
  required String envelope,
  required String masterPassword,
}) async {
  _requireBoundedReceiptKeyEnvelope(envelope);
  _requireBoundedMasterPassword(masterPassword);
  final passwordBytes = utf8.encode(masterPassword);
  Uint8List? envelopeBytes;
  Uint8List? salt;
  Uint8List? nonce;
  Uint8List? cipherText;
  Uint8List? mac;
  List<int>? clear;
  List<int>? hkdfInfo;
  List<int>? aad;
  var clearOwnershipTransferred = false;
  try {
    envelopeBytes = base64Url.decode(envelope);
    final decoded = jsonDecode(utf8.decode(envelopeBytes));
    if (decoded is! Map<String, dynamic> ||
        decoded['v'] != 1 ||
        decoded['profile'] != profileId.value ||
        decoded['kdf'] != 'pbkdf2-hmac-sha256' ||
        decoded['iterations'] != 310000 ||
        decoded['salt'] is! String ||
        decoded['nonce'] is! String ||
        decoded['ciphertext'] is! String ||
        decoded['mac'] is! String) {
      throw const FormatException(
          'Invalid or incompatible receipt key envelope.');
    }
    salt = base64Url.decode(decoded['salt'] as String);
    nonce = base64Url.decode(decoded['nonce'] as String);
    cipherText = base64Url.decode(decoded['ciphertext'] as String);
    mac = base64Url.decode(decoded['mac'] as String);
    if (salt.length != 32 ||
        nonce.length != 12 ||
        cipherText.length != 32 ||
        mac.length != 16) {
      throw const FormatException('Invalid receipt key envelope lengths.');
    }
    final base = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 310000,
      bits: 256,
    ).deriveKey(secretKey: SecretKey(passwordBytes), nonce: salt);
    hkdfInfo = utf8.encode('MyMoneyManager/receipt-key-wrap/v1');
    final wrappingKey = await Hkdf(
      hmac: Hmac.sha256(),
      outputLength: 32,
    ).deriveKey(
      secretKey: base,
      nonce: const [],
      info: hkdfInfo,
    );
    aad = utf8.encode('MMM|receipt-key|v1|${profileId.value}');
    clear = await AesGcm.with256bits().decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
      secretKey: wrappingKey,
      aad: aad,
    );
    if (clear.length != 32) {
      throw const FormatException('Invalid receipt key length.');
    }
    // Ownership of the returned key buffer transfers to the caller, which
    // MUST clear it after its verification operation completes.
    clearOwnershipTransferred = true;
    return clear;
  } on SecretBoxAuthenticationError {
    throw StateError(
        'Master password is incorrect or receipt key envelope was modified.');
  } finally {
    passwordBytes.fillRange(0, passwordBytes.length, 0);
    envelopeBytes?.fillRange(0, envelopeBytes.length, 0);
    salt?.fillRange(0, salt.length, 0);
    nonce?.fillRange(0, nonce.length, 0);
    cipherText?.fillRange(0, cipherText.length, 0);
    mac?.fillRange(0, mac.length, 0);
    hkdfInfo?.fillRange(0, hkdfInfo.length, 0);
    aad?.fillRange(0, aad.length, 0);
    if (!clearOwnershipTransferred) {
      clear?.fillRange(0, clear.length, 0);
    }
  }
}
