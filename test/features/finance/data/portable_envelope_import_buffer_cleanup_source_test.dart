import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File(
    'lib/features/finance/data/encrypted_attachment_service.dart',
  ).readAsStringSync();

  test('portable import delegates to decrypt and clears returned key', () {
    final start = source.indexOf('Future<void> importPortableKeyEnvelope(');
    final end = source.indexOf(
      '/// Wraps this profile\'s receipt key directly',
      start,
    );
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);
    expect(method, contains('decryptPortableKeyEnvelope('));
    expect(
        method,
        contains(
            'await _storage.write(key: _keyName, value: _encode(clear));'));
    expect(method, contains('clear.fillRange(0, clear.length, 0);'));
    expect(method, contains('} finally {'));
  });

  test('read-only decrypt owns and clears temporary crypto buffers', () {
    final start =
        source.indexOf('Future<List<int>> decryptPortableKeyEnvelope(');
    final end = source.indexOf(
      '/// Restores a receipt key only when no key exists',
      start,
    );
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);
    for (final expression in [
      'passwordBytes.fillRange(0, passwordBytes.length, 0);',
      'envelopeBytes?.fillRange(0, envelopeBytes.length, 0);',
      'salt?.fillRange(0, salt.length, 0);',
      'nonce?.fillRange(0, nonce.length, 0);',
      'cipherText?.fillRange(0, cipherText.length, 0);',
      'mac?.fillRange(0, mac.length, 0);',
      'clear?.fillRange(0, clear.length, 0);',
    ]) {
      expect(method, contains(expression));
    }
    expect(method, contains('return List<int>.from(clear);'));
    expect(method, contains('} finally {'));
    expect(method, contains('on SecretBoxAuthenticationError'));
    expect(method, contains("decoded['profile'] != profileId.value"));
    expect(method, contains('iterations: 310000'));
  });
}
