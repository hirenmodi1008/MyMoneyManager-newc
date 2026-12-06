import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/features/finance/data/encrypted_attachment_service.dart';

Future<String> _makeEnvelope(
    ProfileId profileId, String password, List<int> key) async {
  final random = Random(7);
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
  test('decrypts portable receipt key without persisting it', () async {
    final id = ProfileId('profile-x');
    final key = List<int>.generate(32, (i) => i);
    final envelope = await _makeEnvelope(id, 'correct horse battery', key);
    final actual = await decryptPortableReceiptKeyEnvelope(
      profileId: id,
      envelope: envelope,
      masterPassword: 'correct horse battery',
    );
    expect(actual, key);
    actual.fillRange(0, actual.length, 0);
  });

  test('rejects a portable receipt envelope for another profile', () async {
    final envelope = await _makeEnvelope(
      ProfileId('profile-x'),
      'correct horse battery',
      List<int>.filled(32, 9),
    );
    await expectLater(
      decryptPortableReceiptKeyEnvelope(
        profileId: ProfileId('profile-y'),
        envelope: envelope,
        masterPassword: 'correct horse battery',
      ),
      throwsA(anything),
    );
  });
}
