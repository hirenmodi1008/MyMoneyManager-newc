import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('receipt key extraction is inside recovery key cleanup scope', () {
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
    final tryBlock = method.indexOf('    try {');
    final extraction = method.indexOf(
      'receiptBytes = await (await _getKey()).extractBytes();',
    );
    expect(tryBlock, greaterThanOrEqualTo(0));
    expect(extraction, greaterThan(tryBlock));
    expect(method,
        contains('recoveryBytes.fillRange(0, recoveryBytes.length, 0);'));
    expect(method,
        contains('receiptBytes?.fillRange(0, receiptBytes.length, 0);'));
  });
}
