import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();

  test('newly generated key bytes are cleared in a finally block', () {
    final start = source.indexOf('Future<SecretKey> _getKey()');
    final end = source.indexOf('String _encode(', start);
    final method = source.substring(start, end);
    expect(method, contains('final generatedBytes = List<int>.generate(32'));
    expect(method, contains('try {'));
    expect(method,
        contains('await _storage.write(key: _keyName, value: encoded)'));
    expect(method,
        contains('generatedBytes.fillRange(0, generatedBytes.length, 0)'));
    expect(method.indexOf('finally'),
        greaterThan(method.indexOf('_storage.write')));
  });

  test('invalid decoded stored key bytes are cleared before throwing', () {
    final start = source.indexOf('Future<SecretKey> _getKey()');
    final end = source.indexOf('String _encode(', start);
    final method = source.substring(start, end);
    final lengthCheck = method.indexOf('if (keyBytes.length != 32)');
    final clear = method.indexOf(
        'keyBytes.fillRange(0, keyBytes.length, 0)', lengthCheck);
    final throwError = method.indexOf(
        "throw StateError('Attachment encryption key is invalid.')",
        lengthCheck);
    expect(clear, greaterThan(lengthCheck));
    expect(throwError, greaterThan(clear));
  });

  test('generated key is reread from secure storage after writing', () {
    final start = source.indexOf('Future<SecretKey> _getKey()');
    final end = source.indexOf('String _encode(', start);
    final method = source.substring(start, end);
    expect(method, contains('encoded = await _storage.read(key: _keyName)'));
  });
}
