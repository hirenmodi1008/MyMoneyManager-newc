import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recovery envelope import clears decoded temporary buffers', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start =
        source.indexOf('Future<void> importRecoveryKeyProtectedEnvelope(');
    final end = source.indexOf('List<int> _decodeRecoveryKey', start);
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);

    for (final expression in [
      'envelopeBytes?.fillRange(0, envelopeBytes.length, 0);',
      'nonce?.fillRange(0, nonce.length, 0);',
      'cipherText?.fillRange(0, cipherText.length, 0);',
      'mac?.fillRange(0, mac.length, 0);',
      'recoveryBytes.fillRange(0, recoveryBytes.length, 0);',
      'clear?.fillRange(0, clear.length, 0);',
    ]) {
      expect(method, contains(expression));
    }
    expect(method, contains('} finally {'));
    expect(method, contains('on SecretBoxAuthenticationError'));
  });
}
