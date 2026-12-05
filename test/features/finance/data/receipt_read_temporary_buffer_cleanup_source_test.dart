import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('receipt read clears temporary encrypted and plaintext buffers', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<Uint8List> read(');
    final end = source.indexOf('Future<void> remove(', start);
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);

    expect(method, contains('payload.fillRange(0, payload.length, 0);'));
    expect(method, contains('nonce?.fillRange(0, nonce.length, 0);'));
    expect(method, contains('cipherText?.fillRange(0, cipherText.length, 0);'));
    expect(method, contains('macBytes?.fillRange(0, macBytes.length, 0);'));
    expect(method, contains('clear.fillRange(0, clear.length, 0);'));
    expect(method, contains('return Uint8List.fromList(clear);'));
    expect(method, contains('} finally {'));
  });
}
