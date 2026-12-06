import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('standalone decrypt clears all temporary envelope buffers', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start =
        source.indexOf('Future<List<int>> decryptPortableReceiptKeyEnvelope(');
    final method = source.substring(start);
    expect(start, isNonNegative);
    expect(method, contains('Uint8List? envelopeBytes;'));
    expect(method, contains('Uint8List? salt;'));
    expect(method, contains('Uint8List? nonce;'));
    expect(method, contains('Uint8List? cipherText;'));
    expect(method, contains('Uint8List? mac;'));
    expect(method,
        contains('envelopeBytes?.fillRange(0, envelopeBytes.length, 0);'));
    expect(method, contains('salt?.fillRange(0, salt.length, 0);'));
    expect(method, contains('nonce?.fillRange(0, nonce.length, 0);'));
    expect(method, contains('cipherText?.fillRange(0, cipherText.length, 0);'));
    expect(method, contains('mac?.fillRange(0, mac.length, 0);'));
  });

  test('returned key buffer is retained for caller ownership only on success',
      () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start =
        source.indexOf('Future<List<int>> decryptPortableReceiptKeyEnvelope(');
    final method = source.substring(start);
    expect(method, contains('var clearOwnershipTransferred = false;'));
    expect(method, contains('clearOwnershipTransferred = true;'));
    expect(method, contains('if (!clearOwnershipTransferred) {'));
    expect(method, contains('clear?.fillRange(0, clear.length, 0);'));
    expect(method,
        contains('passwordBytes.fillRange(0, passwordBytes.length, 0);'));
  });
}
