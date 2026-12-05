import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recovery export clears associated-data and JSON UTF-8 buffers', () {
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
    expect(method, contains('envelopeJsonBytes = utf8.encode(jsonEncode({'));
    expect(method, contains('return base64Url.encode(envelopeJsonBytes);'));
    final finallyBlock = method.indexOf('    } finally {');
    expect(finallyBlock, isNonNegative);
    final cleanup = method.substring(finallyBlock);
    expect(cleanup, contains('aad?.fillRange(0, aad.length, 0);'));
    expect(
      cleanup,
      contains('envelopeJsonBytes?.fillRange(0, envelopeJsonBytes.length, 0);'),
    );
  });
}
