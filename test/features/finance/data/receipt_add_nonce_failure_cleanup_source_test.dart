import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();
  final start = source.indexOf('Future<void> add({');
  final end = source.indexOf('Future<Uint8List> read(', start);
  final method = source.substring(start, end);

  test('nonce generation is inside the plaintext cleanup try block', () {
    final plain =
        method.indexOf('final plain = await _readBoundedSourceFile(source);');
    final tryStart = method.indexOf('    try {', plain);
    final nonce = method.indexOf('nonce = _randomBytes(12);', tryStart);
    final cleanup =
        method.indexOf('plain.fillRange(0, plain.length, 0);', tryStart);
    expect(plain, greaterThanOrEqualTo(0));
    expect(tryStart, greaterThan(plain));
    expect(nonce, greaterThan(tryStart));
    expect(cleanup, greaterThan(nonce));
  });

  test('nonce cleanup tolerates failure before nonce allocation completes', () {
    expect(method, contains('nonce?.fillRange(0, nonce.length, 0);'));
    expect(method, contains('plain.fillRange(0, plain.length, 0);'));
  });

  test('encryption continues to use the generated nonce', () {
    expect(method, contains('nonce: nonce,'));
    expect(method, contains('nonce: nonce,'));
    expect(method, contains('cipherText: encryptedBytes,'));
    expect(method, contains('mac: macBytes,'));
  });
}
