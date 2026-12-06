import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('decoded stored key working buffer is cleared after SecretKey creation',
      () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<SecretKey> _getKey()');
    final end = source.indexOf('String _encode(', start);
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);
    expect(method, contains('return SecretKey(keyBytes);'));
    expect(method, contains('keyBytes.fillRange(0, keyBytes.length, 0);'));
    expect(method, contains('} finally {'));
  });

  test('invalid stored key length is cleared before throwing', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<SecretKey> _getKey()');
    final end = source.indexOf('String _encode(', start);
    final method = source.substring(start, end);
    final clear = method.indexOf('keyBytes.fillRange(0, keyBytes.length, 0);');
    final invalid = method.indexOf(
      "throw StateError('Attachment encryption key is invalid.');",
    );
    expect(clear, greaterThanOrEqualTo(0));
    expect(invalid, greaterThan(clear));
  });
}
