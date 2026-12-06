import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('receipt add clears cipher output buffers after payload copy', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<void> add({');
    final end = source.indexOf('Future<Uint8List> read(', start);
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);
    expect(method, contains('encryptedBytes = box.cipherText;'));
    expect(method, contains('macBytes = box.mac.bytes;'));
    expect(method, contains('cipherText: encryptedBytes,'));
    expect(method, contains('mac: macBytes,'));
    expect(
        method,
        contains('payload = _composeReceiptPayload('));
    final cleanup = method.substring(method.indexOf('    } finally {'));
    expect(cleanup,
        contains('encryptedBytes?.fillRange(0, encryptedBytes.length, 0);'));
    expect(cleanup, contains('macBytes?.fillRange(0, macBytes.length, 0);'));
  });

  test('cipher output buffers are included in the same failure cleanup scope',
      () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<void> add({');
    final end = source.indexOf('Future<Uint8List> read(', start);
    final method = source.substring(start, end);
    final encrypt = method.indexOf('final box = await _cipher.encrypt(');
    final finallyBlock = method.indexOf('    } finally {', encrypt);
    final clearCipher =
        method.indexOf('encryptedBytes?.fillRange', finallyBlock);
    final clearMac = method.indexOf('macBytes?.fillRange', finallyBlock);
    expect(finallyBlock, greaterThan(encrypt));
    expect(clearCipher, greaterThan(finallyBlock));
    expect(clearMac, greaterThan(clearCipher));
  });
}
