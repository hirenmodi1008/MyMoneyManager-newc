import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../profiles/profile_id.dart';
import 'master_credential_store.dart';
import 'profile_key_envelope_service.dart';

/// Re-wraps profile SQLCipher keys under a new master password.
/// A durable journal is written first; the credential record is committed last.
class MasterPasswordRotationService {
  MasterPasswordRotationService({
    required MasterCredentialStore credentialStore,
    required ProfileKeyEnvelopeStore envelopeStore,
    required MasterPasswordRotationJournalStore journalStore,
    Pbkdf2? pbkdf2,
    AesGcm? aead,
    Random? random,
  })  : _credentials = credentialStore,
        _envelopes = envelopeStore,
        _journal = journalStore,
        _pbkdf2 = pbkdf2 ??
            Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 310000, bits: 256),
        _aead = aead ?? AesGcm.with256bits(),
        _random = random ?? Random.secure();

  static const _iterations = 310000;
  final MasterCredentialStore _credentials;
  final ProfileKeyEnvelopeStore _envelopes;
  final MasterPasswordRotationJournalStore _journal;
  final Pbkdf2 _pbkdf2;
  final AesGcm _aead;
  final Random _random;

  /// [profileIds] MUST include every profile with a wrapped database key.
  /// The current envelope-store contract cannot enumerate profiles itself.
  Future<void> rotate({
    required String currentPassword,
    required String newPassword,
    required List<ProfileId> profileIds,
  }) async {
    _validate(newPassword);
    if (currentPassword == newPassword)
      throw ArgumentError('New password must differ.');
    if (profileIds.isEmpty ||
        profileIds.map((e) => e.value).toSet().length != profileIds.length) {
      throw ArgumentError('Provide a non-empty list of unique profiles.');
    }
    if (await _journal.read() != null)
      throw StateError('Recover the pending rotation first.');

    final oldRecord = await _credentials.readRecord();
    if (oldRecord == null || !await _verify(currentPassword, oldRecord)) {
      throw StateError('Current master password is incorrect.');
    }
    final newRecord = await _newCredential(newPassword);
    final oldKey = await _wrappingKey(currentPassword, oldRecord);
    List<int>? newKey;
    final oldValues = <String, String>{};
    final newValues = <String, String>{};
    try {
      final activeNewKey = await _wrappingKey(newPassword, newRecord);
      newKey = activeNewKey;
      for (final id in profileIds) {
        final value = await _envelopes.read(id);
        if (value == null)
          throw StateError('Missing key envelope for ${id.value}.');
        oldValues[id.value] = value;
        final clear = await _unwrap(id, value, oldKey);
        try {
          newValues[id.value] = await _wrap(id, clear, activeNewKey);
        } finally {
          clear.fillRange(0, clear.length, 0);
        }
      }
      final journal =
          _RotationJournal(oldRecord, newRecord, oldValues, newValues);
      await _journal.write(journal.encode());
      try {
        for (final id in profileIds) {
          await _envelopes.write(id, newValues[id.value]!);
        }
        await _credentials.writeRecord(newRecord);
      } catch (_) {
        // Before the credential commit, roll back immediately. If rollback
        // fails, retain the journal so startup recovery can choose the
        // correct direction from the credential record.
        try {
          for (final id in profileIds) {
            await _envelopes.write(id, oldValues[id.value]!);
          }
          await _credentials.writeRecord(oldRecord);
          await _journal.delete();
        } catch (_) {}
        rethrow;
      }

      // The new credential is now committed and every envelope was written.
      // Journal deletion is cleanup, not part of the transaction commit.
      // In particular, never roll back after a delete error: a platform may
      // have deleted the manifest and then reported an error, in which case
      // rolling back could leave mixed envelopes with no recovery journal.
      // If the journal remains, startup recovery safely rolls forward.
      try {
        await _journal.delete();
      } catch (_) {
        // Keep the committed new-password state. Recovery will finish cleanup
        // if the journal is still present.
      }
    } finally {
      oldKey.fillRange(0, oldKey.length, 0);
      newKey?.fillRange(0, newKey.length, 0);
    }
  }

  /// Run before profile unlock. If the credential commit happened, finish
  /// installing new envelopes; otherwise restore all old envelopes.
  Future<bool> recoverPendingRotation() async {
    final encoded = await _journal.read();
    if (encoded == null) return false;
    final j = _RotationJournal.decode(encoded);
    final current = await _credentials.readRecord();
    final values = current == j.newCredential
        ? j.newEnvelopes
        : current == j.oldCredential
            ? j.oldEnvelopes
            : null;
    if (values == null) {
      throw StateError(
          'Credential does not match rotation journal; profile unlock is blocked.');
    }
    for (final e in values.entries) {
      await _envelopes.write(ProfileId(e.key), e.value);
    }
    await _journal.delete();
    return true;
  }

  Future<bool> _verify(String password, String record) async {
    List<int>? salt;
    List<int>? expected;
    List<int>? actual;
    try {
      final m = _credential(record);
      salt = base64Url.decode(m['salt'] as String);
      expected = base64Url.decode(m['verifier'] as String);
      if (salt.length != 32 || expected.length != 32) return false;
      actual = await _derive(password, salt);
      return _equal(actual, expected);
    } catch (_) {
      return false;
    } finally {
      if (salt != null) salt.fillRange(0, salt.length, 0);
      if (expected != null) expected.fillRange(0, expected.length, 0);
      if (actual != null) actual.fillRange(0, actual.length, 0);
    }
  }

  Future<String> _newCredential(String password) async {
    final salt = _bytes(32);
    List<int>? verifier;
    try {
      verifier = await _derive(password, salt);
      return base64UrlEncode(utf8.encode(jsonEncode({
        'v': 1,
        'kdf': 'pbkdf2-hmac-sha256',
        'iterations': _iterations,
        'salt': base64UrlEncode(salt),
        'verifier': base64UrlEncode(verifier),
      })));
    } finally {
      salt.fillRange(0, salt.length, 0);
      verifier?.fillRange(0, verifier.length, 0);
    }
  }

  Future<List<int>> _derive(String password, List<int> salt) async {
    final bytes = utf8.encode(password);
    final passwordKey = SecretKey(bytes);
    try {
      final derived = await _pbkdf2.deriveKey(
        secretKey: passwordKey,
        nonce: salt,
      );
      try {
        return List<int>.from(await derived.extractBytes());
      } finally {
        derived.destroy();
      }
    } finally {
      passwordKey.destroy();
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Future<List<int>> _wrappingKey(String password, String record) async {
    final salt = base64Url.decode(_credential(record)['salt'] as String);
    final passwordBytes = utf8.encode(password);
    final passwordKey = SecretKey(passwordBytes);
    try {
      final base = await _pbkdf2.deriveKey(
        secretKey: passwordKey,
        nonce: salt,
      );
      try {
        final result =
            await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
          secretKey: base,
          nonce: const [],
          info: utf8.encode('MyMoneyManager/profile-db-key-wrap/v1'),
        );
        try {
          return List<int>.from(await result.extractBytes());
        } finally {
          result.destroy();
        }
      } finally {
        base.destroy();
      }
    } finally {
      passwordKey.destroy();
      passwordBytes.fillRange(0, passwordBytes.length, 0);
      salt.fillRange(0, salt.length, 0);
    }
  }

  Map<String, dynamic> _credential(String record) {
    final encoded = base64Url.decode(record);
    try {
      final m = jsonDecode(utf8.decode(encoded));
      if (m is! Map<String, dynamic> ||
          m['v'] != 1 ||
          m['kdf'] != 'pbkdf2-hmac-sha256' ||
          m['iterations'] != _iterations ||
          m['salt'] is! String ||
          m['verifier'] is! String) {
        throw const FormatException('Invalid master credential record.');
      }
      return m;
    } finally {
      encoded.fillRange(0, encoded.length, 0);
    }
  }

  Future<List<int>> _unwrap(ProfileId id, String value, List<int> key) async {
    final encoded = base64Url.decode(value);
    List<int>? nonce;
    List<int>? cipher;
    List<int>? mac;
    List<int>? clear;
    final wrappingKey = SecretKey(key);
    try {
      final m = jsonDecode(utf8.decode(encoded));
      if (m is! Map<String, dynamic> ||
          m['v'] != 1 ||
          m['nonce'] is! String ||
          m['ciphertext'] is! String ||
          m['mac'] is! String) {
        throw const FormatException('Invalid profile key envelope.');
      }
      nonce = base64Url.decode(m['nonce'] as String);
      cipher = base64Url.decode(m['ciphertext'] as String);
      mac = base64Url.decode(m['mac'] as String);
      if (nonce.length != 12 || cipher.length != 32 || mac.length != 16) {
        throw const FormatException('Invalid profile key envelope lengths.');
      }
      clear = await _aead.decrypt(
        SecretBox(cipher, nonce: nonce, mac: Mac(mac)),
        secretKey: wrappingKey,
        aad: _aad(id),
      );
      if (clear.length != 32) {
        throw const FormatException('Invalid database key.');
      }
      return List<int>.from(clear);
    } finally {
      wrappingKey.destroy();
      encoded.fillRange(0, encoded.length, 0);
      nonce?.fillRange(0, nonce.length, 0);
      cipher?.fillRange(0, cipher.length, 0);
      mac?.fillRange(0, mac.length, 0);
      clear?.fillRange(0, clear.length, 0);
    }
  }

  Future<String> _wrap(ProfileId id, List<int> clear, List<int> key) async {
    final nonce = _bytes(12);
    final wrappingKey = SecretKey(key);
    try {
      final box = await _aead.encrypt(clear,
          secretKey: wrappingKey, nonce: nonce, aad: _aad(id));
      return base64UrlEncode(utf8.encode(jsonEncode({
        'v': 1,
        'nonce': base64UrlEncode(nonce),
        'ciphertext': base64UrlEncode(box.cipherText),
        'mac': base64UrlEncode(box.mac.bytes),
      })));
    } finally {
      wrappingKey.destroy();
      nonce.fillRange(0, nonce.length, 0);
    }
  }

  List<int> _aad(ProfileId id) =>
      utf8.encode('MMM|profile-db-key|v1|${id.value}');
  List<int> _bytes(int n) => List<int>.generate(n, (_) => _random.nextInt(256));
  bool _equal(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  void _validate(String p) {
    if (p.trim().isEmpty || p.runes.length < 8) {
      throw ArgumentError(
          'Master password must contain at least 8 characters.');
    }
  }
}

abstract interface class MasterPasswordRotationJournalStore {
  Future<String?> read();
  Future<void> write(String encoded);
  Future<void> delete();
}

class _RotationJournal {
  const _RotationJournal(this.oldCredential, this.newCredential,
      this.oldEnvelopes, this.newEnvelopes);
  final String oldCredential, newCredential;
  final Map<String, String> oldEnvelopes, newEnvelopes;
  String encode() => base64UrlEncode(utf8.encode(jsonEncode({
        'v': 1,
        'oldCredential': oldCredential,
        'newCredential': newCredential,
        'oldEnvelopes': oldEnvelopes,
        'newEnvelopes': newEnvelopes,
      })));
  static _RotationJournal decode(String encoded) {
    final m = jsonDecode(utf8.decode(base64Url.decode(encoded)));
    if (m is! Map<String, dynamic> ||
        m['v'] != 1 ||
        m['oldCredential'] is! String ||
        m['newCredential'] is! String ||
        m['oldEnvelopes'] is! Map ||
        m['newEnvelopes'] is! Map) {
      throw const FormatException('Invalid password rotation journal.');
    }
    final old = Map<String, dynamic>.from(m['oldEnvelopes'] as Map);
    final fresh = Map<String, dynamic>.from(m['newEnvelopes'] as Map);
    if (old.isEmpty ||
        old.keys.toSet().difference(fresh.keys.toSet()).isNotEmpty ||
        fresh.keys.toSet().difference(old.keys.toSet()).isNotEmpty ||
        old.values.any((v) => v is! String) ||
        fresh.values.any((v) => v is! String)) {
      throw const FormatException('Inconsistent password rotation journal.');
    }
    return _RotationJournal(
        m['oldCredential'] as String,
        m['newCredential'] as String,
        old.cast<String, String>(),
        fresh.cast<String, String>());
  }
}
