import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File(
    'lib/features/finance/data/encrypted_attachment_service.dart',
  ).readAsStringSync();

  test('receipt add owns and clears its AAD buffer', () {
    final start = source.indexOf('Future<void> add(');
    final end = source.indexOf('Future<Uint8List> read(', start);
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);
    expect(method, contains('List<int>? aad;'));
    expect(method,
        contains(r"aad = utf8Bytes('${profileId.value}|$transactionId');"));
    expect(method, contains('aad: aad,'));
    expect(method, contains('aad?.fillRange(0, aad.length, 0);'));
  });

  test('receipt read owns and clears its AAD buffer', () {
    final start = source.indexOf('Future<Uint8List> read(');
    final end = source.indexOf('Future<void> remove(', start);
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);
    expect(method, contains('List<int>? aad;'));
    expect(method,
        contains(r"aad = utf8Bytes('${profileId.value}|$transactionId');"));
    expect(method, contains('aad: aad,'));
    expect(method, contains('aad?.fillRange(0, aad.length, 0);'));
  });

  test('AAD cleanup is inside each operation finally block', () {
    for (final signature in ['Future<void> add(', 'Future<Uint8List> read(']) {
      final start = source.indexOf(signature);
      final end = source.indexOf(
        signature == 'Future<void> add('
            ? 'Future<Uint8List> read('
            : 'Future<void> remove(',
        start,
      );
      final method = source.substring(start, end);
      expect(method, contains('} finally {'));
      expect(method, contains('aad?.fillRange(0, aad.length, 0);'));
    }
  });
}
