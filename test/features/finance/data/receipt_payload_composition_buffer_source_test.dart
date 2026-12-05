import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('receipt payload composition uses one fixed-size output buffer', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Uint8List _composeReceiptPayload(');
    final end =
        source.indexOf('Future<void> _ensureRealReceiptDirectory(', start);
    final helper = source.substring(start, end);
    expect(start, isNonNegative);
    expect(helper,
        contains('Uint8List(nonce.length + cipherText.length + mac.length)'));
    expect(helper, contains('payload.setRange('));
    expect(helper, isNot(contains('[...nonce')));
  });

  test('partially composed payload is cleared when assembly fails', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Uint8List _composeReceiptPayload(');
    final end =
        source.indexOf('Future<void> _ensureRealReceiptDirectory(', start);
    final helper = source.substring(start, end);
    final catchBlock = helper.indexOf('} catch (_) {');
    final clear =
        helper.indexOf('payload.fillRange(0, payload.length, 0);', catchBlock);
    final rethrowIndex = helper.indexOf('rethrow;', clear);
    expect(catchBlock, isNonNegative);
    expect(clear, greaterThan(catchBlock));
    expect(rethrowIndex, greaterThan(clear));
  });
}
