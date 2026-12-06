import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File(
    'lib/features/finance/data/encrypted_attachment_service.dart',
  ).readAsStringSync();

  test(
      'read-only portable key decrypt clears temporary HKDF info and AAD buffers',
      () {
    final start =
        source.indexOf('Future<List<int>> decryptPortableKeyEnvelope({');
    final end = source.indexOf(
      '/// Restores a receipt key only when no key exists',
      start,
    );
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);
    expect(
        method,
        contains(
            "hkdfInfo = utf8.encode('MyMoneyManager/receipt-key-wrap/v1');"));
    expect(
        method,
        contains(
            "aad = utf8.encode('MMM|receipt-key|v1|\${profileId.value}');"));
    expect(method, contains('info: hkdfInfo,'));
    expect(method, contains('aad: aad,'));
    final cleanup = method.substring(method.indexOf('    } finally {'));
    expect(cleanup, contains('hkdfInfo?.fillRange(0, hkdfInfo.length, 0);'));
    expect(cleanup, contains('aad?.fillRange(0, aad.length, 0);'));
  });

  test('recovery key import clears its temporary AAD buffer', () {
    final start =
        source.indexOf('Future<void> importRecoveryKeyProtectedEnvelope({');
    final end = source.indexOf('List<int> _decodeRecoveryKey(', start);
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final method = source.substring(start, end);
    expect(
        method,
        contains(
            "aad = utf8.encode('MMM|receipt-recovery|v1|\${profileId.value}');"));
    expect(method, contains('aad: aad,'));
    final cleanup = method.substring(method.indexOf('    } finally {'));
    expect(cleanup, contains('aad?.fillRange(0, aad.length, 0);'));
  });
}
