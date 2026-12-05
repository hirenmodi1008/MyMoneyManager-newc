import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File(
    'lib/features/finance/data/encrypted_attachment_service.dart',
  ).readAsStringSync();

  test('portable decrypt clears temporary HKDF info and AAD buffers', () {
    final start = source.indexOf(
      'Future<List<int>> decryptPortableReceiptKeyEnvelope({',
    );
    expect(start, isNonNegative);
    final method = source.substring(start);
    expect(method, contains('List<int>? hkdfInfo;'));
    expect(method, contains('List<int>? aad;'));
    expect(
      method,
      contains("hkdfInfo = utf8.encode('MyMoneyManager/receipt-key-wrap/v1');"),
    );
    expect(method, contains('info: hkdfInfo,'));
    expect(method, contains('aad: aad,'));
    expect(method, contains('hkdfInfo?.fillRange(0, hkdfInfo.length, 0);'));
    expect(method, contains('aad?.fillRange(0, aad.length, 0);'));
  });

  test('portable decrypt still transfers successful key ownership to caller',
      () {
    final start = source.indexOf(
      'Future<List<int>> decryptPortableReceiptKeyEnvelope({',
    );
    final method = source.substring(start);
    expect(method, contains('clearOwnershipTransferred = true;'));
    expect(method, contains('return clear;'));
    expect(method, contains('if (!clearOwnershipTransferred)'));
  });
}
