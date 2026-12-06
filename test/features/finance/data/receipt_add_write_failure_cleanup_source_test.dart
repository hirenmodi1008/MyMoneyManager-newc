import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('failed receipt write attempts partial regular-file cleanup', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<void> add({');
    final end = source.indexOf('Future<Uint8List> read(', start);
    final method = source.substring(start, end);
    final write =
        method.indexOf('await destination.writeAsBytes(payload, flush: true);');
    final catchBlock = method.indexOf('} catch (_) {', write);
    final cleanup = method.indexOf(
        'await _bestEffortDeleteReceiptFile(destination);', catchBlock);
    final rethrowIndex = method.indexOf('rethrow;', cleanup);
    expect(write, isNonNegative);
    expect(catchBlock, greaterThan(write));
    expect(cleanup, greaterThan(catchBlock));
    expect(rethrowIndex, greaterThan(cleanup));
  });

  test('cleanup helper does not follow a symbolic link', () {
    final source = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<void> _bestEffortDeleteReceiptFile(');
    final end =
        source.indexOf('Future<void> _ensureRealReceiptDirectory(', start);
    final helper = source.substring(start, end);
    expect(helper,
        contains('FileSystemEntity.type(validated.path, followLinks: false)'));
    expect(helper, contains('FileSystemEntityType.file'));
    expect(helper, contains('await validated.delete();'));
  });
}
