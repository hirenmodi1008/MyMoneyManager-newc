import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();

  test('portable key export clears its UTF-8 password buffer', () {
    final start = source.indexOf('Future<String> exportPortableKeyEnvelope(');
    final end =
        source.indexOf('Future<void> importPortableKeyEnvelope(', start);
    final method = source.substring(start, end);
    expect(method,
        contains('final passwordBytes = utf8.encode(verifiedMasterPassword);'));
    expect(method, contains('secretKey: SecretKey(passwordBytes)'));
    expect(method,
        contains('passwordBytes.fillRange(0, passwordBytes.length, 0);'));
  });

  test('portable key import clears its UTF-8 password buffer', () {
    final start = source.indexOf('Future<void> importPortableKeyEnvelope(');
    final end = source.indexOf(
        'Future<String> exportRecoveryKeyProtectedEnvelope(', start);
    final method = source.substring(start, end);
    expect(method, contains('decryptPortableKeyEnvelope('));
    expect(method, contains('clear.fillRange(0, clear.length, 0);'));
    expect(
        method,
        contains(
            'finally {\n      passwordBytes.fillRange(0, passwordBytes.length, 0);'));
  });

  test('standalone portable key decrypt clears its UTF-8 password buffer', () {
    final start =
        source.indexOf('Future<List<int>> decryptPortableReceiptKeyEnvelope(');
    final method = source.substring(start);
    expect(method, contains('secretKey: SecretKey(passwordBytes)'));
    expect(
        method,
        contains(
            'finally {\n    passwordBytes.fillRange(0, passwordBytes.length, 0);'));
  });

  test('portable envelope KDF iteration count remains unchanged', () {
    expect(source, contains('iterations: 310000'));
    expect(source, contains("'kdf': 'pbkdf2-hmac-sha256'"));
  });
}
