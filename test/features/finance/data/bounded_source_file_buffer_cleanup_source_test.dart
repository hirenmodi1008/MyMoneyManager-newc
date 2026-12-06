import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();
  final start = source.indexOf('Future<Uint8List> _readBoundedSourceFile(');
  final end = source.indexOf('Future<File> _resolveReceiptFile(', start);
  final method = source.substring(start, end);

  test('source bytes are copied before the temporary buffer is cleared', () {
    final copy = method.indexOf('return Uint8List.fromList(bytes);');
    final cleanup = method.indexOf('bytes.fillRange(0, bytes.length, 0);');
    expect(copy, greaterThanOrEqualTo(0));
    expect(cleanup, greaterThan(copy));
  });

  test('temporary source buffer cleanup is protected by finally', () {
    expect(
        method,
        contains(
            '} finally {\n        // The returned copy belongs to the caller; clear this temporary read buffer.\n        bytes.fillRange(0, bytes.length, 0);\n      }'));
  });

  test('file handle still closes even if reading or copying fails', () {
    expect(method, contains('} finally {\n      await handle.close();\n    }'));
  });
}
