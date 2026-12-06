import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();

  test('stored receipt key encoding has an exact 43 character bound', () {
    expect(source, contains('if (value.length != 43'));
    expect(source, contains(r"RegExp(r'^[A-Za-z0-9_-]{43}
  });

  test('encoded value is validated before base64 decoding', () {
    final start = source.indexOf('List<int> _decode(String value)');
    final end =
        source.indexOf('Future<List<Map<String, Object?>>> list(', start);
    final method = source.substring(start, end);
    expect(method.indexOf('value.length != 43'),
        lessThan(method.indexOf('base64Url.decode')));
    expect(method, contains("base64Url.decode('\$value=')"));
  });

  test('decoded key length is checked and invalid buffer is cleared', () {
    final start = source.indexOf('List<int> _decode(String value)');
    final end =
        source.indexOf('Future<List<Map<String, Object?>>> list(', start);
    final method = source.substring(start, end);
    final check = method.indexOf('if (bytes.length != 32)');
    final clear = method.indexOf('bytes.fillRange(0, bytes.length, 0)', check);
    final throwError = method.indexOf('throw const FormatException', check);
    expect(clear, greaterThan(check));
    expect(throwError, greaterThan(clear));
  });
}
).hasMatch(value)"));
  });

  test('encoded value is validated before base64 decoding', () {
    final start = source.indexOf('List<int> _decode(String value)');
    final end =
        source.indexOf('Future<List<Map<String, Object?>>> list(', start);
    final method = source.substring(start, end);
    expect(method.indexOf('value.length != 43'),
        lessThan(method.indexOf('base64Url.decode')));
    expect(method, contains("base64Url.decode('\$value=')"));
  });

  test('decoded key length is checked and invalid buffer is cleared', () {
    final start = source.indexOf('List<int> _decode(String value)');
    final end =
        source.indexOf('Future<List<Map<String, Object?>>> list(', start);
    final method = source.substring(start, end);
    final check = method.indexOf('if (bytes.length != 32)');
    final clear = method.indexOf('bytes.fillRange(0, bytes.length, 0)', check);
    final throwError = method.indexOf('throw const FormatException', check);
    expect(clear, greaterThan(check));
    expect(throwError, greaterThan(clear));
  });
}
