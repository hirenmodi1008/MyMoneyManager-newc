import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/features/finance/data/encrypted_attachment_service.dart';

class MemoryReceiptKeyStorage implements ReceiptKeyStorage {
  final Map<String, String> values = {};

  @override
  Future<String?> read({required String key}) async => values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
  }
}

Future<String> makeEnvelope(
  ProfileId profileId,
  String password,
  List<int> key,
) async {
  final random = Random(17);
  final salt = List<int>.generate(32, (_) => random.nextInt(256));
  final nonce = List<int>.generate(12, (_) => random.nextInt(256));
  final base = await Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 310000,
    bits: 256,
  ).deriveKey(
    secretKey: SecretKey(utf8.encode(password)),
    nonce: salt,
  );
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
    aad: utf8.encode('MMM|receipt-key|v1|${profileId.value}'),
  );
  return base64Url.encode(utf8.encode(jsonEncode({
    'v': 1,
    'profile': profileId.value,
    'kdf': 'pbkdf2-hmac-sha256',
    'iterations': 310000,
    'salt': base64Url.encode(salt),
    'nonce': base64Url.encode(nonce),
    'ciphertext': base64Url.encode(box.cipherText),
    'mac': base64Url.encode(box.mac.bytes),
  })));
}

void main() {
  test('installs portable receipt key without an open database', () async {
    final id = ProfileId('profile-install');
    const password = 'correct horse battery';
    final expectedKey = List<int>.generate(32, (i) => 200 - i);
    final envelope = await makeEnvelope(id, password, expectedKey);
    final storage = MemoryReceiptKeyStorage();
    final service = EncryptedAttachmentService(
      profileId: id,
      keyStorage: storage,
    );

    await service.importPortableKeyEnvelope(
      envelope: envelope,
      verifiedMasterPassword: password,
    );

    final encoded = storage.values['mmm_attachment_key_${id.value}'];
    expect(encoded, isNotNull);
    expect(base64Url.decode(base64Url.normalize(encoded!)), expectedKey);
  });

  test('refuses to overwrite an existing receipt key', () async {
    final id = ProfileId('profile-existing');
    const password = 'correct horse battery';
    final envelope = await makeEnvelope(
      id,
      password,
      List<int>.filled(32, 71),
    );
    final storage = MemoryReceiptKeyStorage();
    final storageKey = 'mmm_attachment_key_${id.value}';
    storage.values[storageKey] = base64Url.encode(List<int>.filled(32, 9));
    final original = storage.values[storageKey];
    final service = EncryptedAttachmentService(
      profileId: id,
      keyStorage: storage,
    );

    await expectLater(
      service.importPortableKeyEnvelope(
        envelope: envelope,
        verifiedMasterPassword: password,
      ),
      throwsA(isA<StateError>()),
    );
    expect(storage.values[storageKey], original);
  });

  test('wrong password and profile substitution do not install a key',
      () async {
    final id = ProfileId('profile-wrong-password');
    const password = 'correct horse battery';
    final envelope = await makeEnvelope(
      id,
      password,
      List<int>.filled(32, 33),
    );
    final storage = MemoryReceiptKeyStorage();
    final service = EncryptedAttachmentService(
      profileId: id,
      keyStorage: storage,
    );

    await expectLater(
      service.importPortableKeyEnvelope(
        envelope: envelope,
        verifiedMasterPassword: 'incorrect password',
      ),
      throwsA(isA<StateError>()),
    );
    expect(storage.values, isEmpty);

    final wrongProfileService = EncryptedAttachmentService(
      profileId: ProfileId('different-profile'),
      keyStorage: storage,
    );
    await expectLater(
      wrongProfileService.importPortableKeyEnvelope(
        envelope: envelope,
        verifiedMasterPassword: password,
      ),
      throwsA(anything),
    );
    expect(storage.values, isEmpty);
  });
}
