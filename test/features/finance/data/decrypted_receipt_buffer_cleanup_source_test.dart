import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();
  final start = source.indexOf('Future<Uint8List> read(');
  final end = source.indexOf('Future<void> remove(', start);
  final method = source.substring(start, end);

  test('decrypted receipt is copied for caller before source buffer cleanup',
      () {
    final copy = method.indexOf('return Uint8List.fromList(clear);');
    final cleanup = method.indexOf('clear.fillRange(0, clear.length, 0);');
    expect(copy, greaterThanOrEqualTo(0));
    expect(cleanup, greaterThan(copy));
    expect(
        method, contains('try {\n        return Uint8List.fromList(clear);'));
    expect(method,
        contains('finally {\n        clear.fillRange(0, clear.length, 0);'));
  });

  test('cleanup applies even when creating the returned copy throws', () {
    expect(
        method,
        contains(
            'try {\n        return Uint8List.fromList(clear);\n      } finally {'));
  });
}
