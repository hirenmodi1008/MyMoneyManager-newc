import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();
  final start = source.indexOf('Future<Uint8List> _readBoundedReceiptPayload(');
  final end = source.indexOf('List<int> _randomBytes(', start);
  final method = source.substring(start, end);

  test('encrypted payload is copied before temporary buffer cleanup', () {
    final copy = method.indexOf('return Uint8List.fromList(payload);');
    final cleanup = method.indexOf('payload.fillRange(0, payload.length, 0);');
    expect(copy, greaterThanOrEqualTo(0));
    expect(cleanup, greaterThan(copy));
  });

  test('temporary payload cleanup is protected by finally', () {
    expect(
        method,
        contains(
            '} finally {\n        // The returned copy belongs to the caller; clear this temporary read buffer.\n        payload.fillRange(0, payload.length, 0);\n      }'));
  });

  test('file handle closes after payload cleanup on success or failure', () {
    expect(method, contains('} finally {\n      await handle.close();\n    }'));
  });
}
