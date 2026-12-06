import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File(
    'lib/features/finance/data/encrypted_attachment_service.dart',
  ).readAsStringSync();
  final start = source.indexOf('Future<void> add({');
  final end = source.indexOf('Future<Uint8List> read(', start);
  final method = source.substring(start, end);

  group('receipt add encryption output buffer cleanup', () {
    test('captures AAD, ciphertext and MAC in owned references', () {
      expect(method, contains('List<int>? aad;'));
      expect(method, contains('List<int>? encryptedBytes;'));
      expect(method, contains('List<int>? macBytes;'));
      expect(method, contains('aad = utf8Bytes'));
      expect(method, contains('encryptedBytes = box.cipherText;'));
      expect(method, contains('macBytes = box.mac.bytes;'));
    });

    test('copies encryption output into the receipt payload', () {
      expect(
          method,
          contains('payload = _composeReceiptPayload('));
      expect(method, contains('cipherText: encryptedBytes,'));
      expect(method, contains('mac: macBytes,'));
    });

    test('clears plaintext, AAD and encryption temporaries in finally', () {
      final cleanupStart = method.indexOf('    } finally {');
      final cleanupEnd = method.indexOf('    try {', cleanupStart);
      final cleanup = method.substring(cleanupStart, cleanupEnd);
      expect(cleanup, contains('plain.fillRange(0, plain.length, 0);'));
      expect(cleanup, contains('nonce?.fillRange(0, nonce.length, 0);'));
      expect(cleanup, contains('aad?.fillRange(0, aad.length, 0);'));
      expect(cleanup,
          contains('encryptedBytes?.fillRange(0, encryptedBytes.length, 0);'));
      expect(cleanup, contains('macBytes?.fillRange(0, macBytes.length, 0);'));
    });

    test('retains payload cleanup after file and database work', () {
      expect(method, contains('payload.fillRange(0, payload.length, 0);'));
    });
  });
}
