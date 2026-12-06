import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();

  test('recovery key accepts only 43 base64url characters', () {
    final start = source.indexOf('List<int> _decodeRecoveryKey(String value)');
    final end = source.indexOf('Future<void> add(', start);
    final method = source.substring(start, end);
    expect(method, contains('normalized.length != 43'));
    expect(method, contains(r"RegExp(r'^[A-Za-z0-9_-]{43}
  });

  test('recovery key alphabet and length are validated before decoding', () {
    final start = source.indexOf('List<int> _decodeRecoveryKey(String value)');
    final end = source.indexOf('Future<void> add(', start);
    final method = source.substring(start, end);
    expect(method.indexOf('normalized.length != 43'),
        lessThan(method.indexOf('base64Url.decode')));
  });

  test('decoded invalid recovery key buffer is cleared before throwing', () {
    final start = source.indexOf('List<int> _decodeRecoveryKey(String value)');
    final end = source.indexOf('Future<void> add(', start);
    final method = source.substring(start, end);
    final check = method.indexOf('if (decoded.length != 32)');
    final clear =
        method.indexOf('decoded.fillRange(0, decoded.length, 0)', check);
    final error = method.indexOf('throw const FormatException', check);
    expect(clear, greaterThan(check));
    expect(error, greaterThan(clear));
  });

  test('valid recovery key is returned for caller cleanup', () {
    final start = source.indexOf('List<int> _decodeRecoveryKey(String value)');
    final end = source.indexOf('Future<void> add(', start);
    final method = source.substring(start, end);
    expect(method, contains('return decoded;'));
  });
}
).hasMatch(normalized)"));
  });

  test('recovery key alphabet and length are validated before decoding', () {
    final start = source.indexOf('List<int> _decodeRecoveryKey(String value)');
    final end = source.indexOf('Future<void> add(', start);
    final method = source.substring(start, end);
    expect(method.indexOf('normalized.length != 43'),
        lessThan(method.indexOf('base64Url.decode')));
  });

  test('decoded invalid recovery key buffer is cleared before throwing', () {
    final start = source.indexOf('List<int> _decodeRecoveryKey(String value)');
    final end = source.indexOf('Future<void> add(', start);
    final method = source.substring(start, end);
    final check = method.indexOf('if (decoded.length != 32)');
    final clear =
        method.indexOf('decoded.fillRange(0, decoded.length, 0)', check);
    final error = method.indexOf('throw const FormatException', check);
    expect(clear, greaterThan(check));
    expect(error, greaterThan(clear));
  });

  test('valid recovery key is returned for caller cleanup', () {
    final start = source.indexOf('List<int> _decodeRecoveryKey(String value)');
    final end = source.indexOf('Future<void> add(', start);
    final method = source.substring(start, end);
    expect(method, contains('return decoded;'));
  });
}
