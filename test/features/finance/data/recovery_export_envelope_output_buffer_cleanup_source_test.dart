import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recovery export clears nonce and encrypted output buffers', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf(
      'Future<String> exportRecoveryKeyProtectedEnvelope(',
    );
    final end = source.indexOf(
      '/// Imports a recovery-key-protected receipt key',
      start,
    );
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);
    final finallyBlock = method.indexOf('    } finally {');
    expect(finallyBlock, isNonNegative);
    final cleanup = method.substring(finallyBlock);
    expect(cleanup, contains('nonce?.fillRange(0, nonce.length, 0);'));
    expect(
        cleanup, contains('cipherText?.fillRange(0, cipherText.length, 0);'));
    expect(cleanup, contains('macBytes?.fillRange(0, macBytes.length, 0);'));
    expect(method, contains("'ciphertext': base64Url.encode(cipherText),"));
    expect(method, contains("'mac': base64Url.encode(macBytes),"));
  });
}
