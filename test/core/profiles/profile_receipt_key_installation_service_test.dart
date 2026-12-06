import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/profiles/profile_receipt_key_installation_service.dart';
import 'package:my_money_manager/core/profiles/profile_registry.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/core/security/profile_key_envelope_service.dart';
import 'package:my_money_manager/features/finance/data/encrypted_attachment_service.dart';
import 'package:my_money_manager/features/profiles/domain/profile.dart';

class _CredentialStore implements MasterCredentialStore {
  String? value;
  @override
  Future<String?> readRecord() async => value;
  @override
  Future<void> writeRecord(String record) async => value = record;
  @override
  Future<void> deleteRecord() async => value = null;
}

class _EnvelopeStore implements ProfileKeyEnvelopeStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(ProfileId id) async => values[id.value];
  @override
  Future<void> write(ProfileId id, String value) async =>
      values[id.value] = value;
  @override
  Future<void> delete(ProfileId id) async => values.remove(id.value);
  @override
  Future<bool> contains(ProfileId id) async => values.containsKey(id.value);
}

class _RegistryStore implements ProfileRegistryStore {
  _RegistryStore(this.profiles);
  final List<FinanceProfile> profiles;
  @override
  Future<List<FinanceProfile>> readAll() async => List.of(profiles);
  @override
  Future<void> writeAll(List<FinanceProfile> profiles) async {}
}

class _ReceiptStorage implements ReceiptKeyStorage {
  final Map<String, String> values = {};
  @override
  Future<String?> read({required String key}) async => values[key];
  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
  }
}

Future<String> _receiptEnvelope(ProfileId id, String password) async {
  final key = List<int>.generate(32, (i) => (i * 7 + 19) % 256);
  final random = Random(31);
  final salt = List<int>.generate(32, (_) => random.nextInt(256));
  final nonce = List<int>.generate(12, (_) => random.nextInt(256));
  final base = await Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 310000,
    bits: 256,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
  final wrapping = await Hkdf(
    hmac: Hmac.sha256(),
    outputLength: 32,
  ).deriveKey(
    secretKey: base,
    nonce: const [],
    info: utf8.encode('MyMoneyManager/receipt-key-wrap/v1'),
  );
  final box = await AesGcm.with256bits().encrypt(
    key,
    secretKey: wrapping,
    nonce: nonce,
    aad: utf8.encode('MMM|receipt-key|v1|${id.value}'),
  );
  return base64Url.encode(utf8.encode(jsonEncode({
    'v': 1,
    'profile': id.value,
    'kdf': 'pbkdf2-hmac-sha256',
    'iterations': 310000,
    'salt': base64Url.encode(salt),
    'nonce': base64Url.encode(nonce),
    'ciphertext': base64Url.encode(box.cipherText),
    'mac': base64Url.encode(box.mac.bytes),
  })));
}

void main() {
  const password = 'verified master password';
  final id = ProfileId('receipt-install-profile');
  late _EnvelopeStore dbEnvelopeStore;
  late ProfileKeyEnvelopeService dbKeyEnvelopes;
  late _ReceiptStorage receiptStorage;
  late ProfileRegistry registry;
  late ProfileReceiptKeyInstallationService installer;

  setUp(() async {
    final credentials = _CredentialStore();
    await MasterCredentialService(store: credentials)
        .setMasterPassword(password);
    dbEnvelopeStore = _EnvelopeStore();
    dbKeyEnvelopes = ProfileKeyEnvelopeService(
      credentialStore: credentials,
      envelopeStore: dbEnvelopeStore,
    );
    receiptStorage = _ReceiptStorage();
    registry = ProfileRegistry(_RegistryStore([
      FinanceProfile(
        id: id.value,
        name: 'Personal',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]));
    installer = ProfileReceiptKeyInstallationService(
      registry: registry,
      databaseKeyEnvelopes: dbKeyEnvelopes,
      receiptKeyStorage: receiptStorage,
    );
  });

  test('installs and reads back receipt key after database key setup',
      () async {
    await dbKeyEnvelopes.wrapDatabaseKey(
      profileId: id,
      databaseKey: List<int>.filled(32, 44),
      verifiedMasterPassword: password,
    );
    final envelope = await _receiptEnvelope(id, password);

    await installer.installPortableKey(
      profileId: id,
      portableEnvelope: envelope,
      verifiedMasterPassword: password,
    );

    final stored = receiptStorage.values['mmm_attachment_key_${id.value}'];
    expect(stored, isNotNull);
    expect(base64Url.decode(base64Url.normalize(stored!)), hasLength(32));
  });

  test('rejects unknown registry profile', () async {
    await dbKeyEnvelopes.wrapDatabaseKey(
      profileId: id,
      databaseKey: List<int>.filled(32, 44),
      verifiedMasterPassword: password,
    );
    await expectLater(
      installer.installPortableKey(
        profileId: ProfileId('unknown-profile'),
        portableEnvelope: await _receiptEnvelope(id, password),
        verifiedMasterPassword: password,
      ),
      throwsA(isA<StateError>()),
    );
    expect(receiptStorage.values, isEmpty);
  });

  test('requires database key envelope before receipt key installation',
      () async {
    await expectLater(
      installer.installPortableKey(
        profileId: id,
        portableEnvelope: await _receiptEnvelope(id, password),
        verifiedMasterPassword: password,
      ),
      throwsA(isA<StateError>()),
    );
    expect(receiptStorage.values, isEmpty);
  });

  test('wrong password does not install receipt key', () async {
    await dbKeyEnvelopes.wrapDatabaseKey(
      profileId: id,
      databaseKey: List<int>.filled(32, 44),
      verifiedMasterPassword: password,
    );
    await expectLater(
      installer.installPortableKey(
        profileId: id,
        portableEnvelope: await _receiptEnvelope(id, password),
        verifiedMasterPassword: 'wrong password',
      ),
      throwsA(isA<StateError>()),
    );
    expect(receiptStorage.values, isEmpty);
  });

  test('does not overwrite an existing receipt key', () async {
    await dbKeyEnvelopes.wrapDatabaseKey(
      profileId: id,
      databaseKey: List<int>.filled(32, 44),
      verifiedMasterPassword: password,
    );
    const keyName = 'mmm_attachment_key_receipt-install-profile';
    receiptStorage.values[keyName] = base64Url.encode(List<int>.filled(32, 8));
    final original = receiptStorage.values[keyName];

    await expectLater(
      installer.installPortableKey(
        profileId: id,
        portableEnvelope: await _receiptEnvelope(id, password),
        verifiedMasterPassword: password,
      ),
      throwsA(isA<StateError>()),
    );
    expect(receiptStorage.values[keyName], original);
  });
}
