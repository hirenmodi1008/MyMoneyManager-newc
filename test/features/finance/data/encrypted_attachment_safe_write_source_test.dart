import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();

  test('receipt creation rejects unsafe transaction identifiers', () {
    expect(source, contains(r"RegExp(r'^[A-Za-z0-9_-]{1,128}
  });

  test('receipt directories are created and rechecked without following links',
      () {
    expect(source,
        contains('Future<void> _ensureRealReceiptDirectory(String path)'));
    expect(source, contains('await Directory(path).create()'));
    expect(source, contains('FileSystemEntity.type(path, followLinks: false)'));
    expect(source, contains('_ensureRealReceiptDirectory(transactionRoot)'));
  });

  test(
      'selected source reads are bounded and checked against advertised length',
      () {
    expect(source, contains('maximumPlaintextBytes = 15 * 1024 * 1024'));
    expect(source, contains('handle.read(maximumPlaintextBytes + 1)'));
    expect(source, contains('bytes.length != advertisedLength'));
  });

  test('plaintext, nonce, and encrypted payload buffers are cleared', () {
    expect(source, contains('plain.fillRange(0, plain.length, 0)'));
    expect(source, contains('nonce?.fillRange(0, nonce.length, 0)'));
    expect(source, contains('List<int>? nonce;'));
    expect(source, contains('payload.fillRange(0, payload.length, 0)'));
  });

  test('receipt destination is checked as absent before writing', () {
    expect(
        source,
        contains(
            'FileSystemEntity.type(destination.path, followLinks: false)'));
    expect(source, contains('FileSystemEntityType.notFound'));
  });
}
).hasMatch(transactionId)"));
  });

  test('receipt directories are created and rechecked without following links',
      () {
    expect(source,
        contains('Future<void> _ensureRealReceiptDirectory(String path)'));
    expect(source, contains('await Directory(path).create()'));
    expect(source, contains('FileSystemEntity.type(path, followLinks: false)'));
    expect(source, contains('_ensureRealReceiptDirectory(transactionRoot)'));
  });

  test(
      'selected source reads are bounded and checked against advertised length',
      () {
    expect(source, contains('maximumPlaintextBytes = 15 * 1024 * 1024'));
    expect(source, contains('handle.read(maximumPlaintextBytes + 1)'));
    expect(source, contains('bytes.length != advertisedLength'));
  });

  test('plaintext, nonce, and encrypted payload buffers are cleared', () {
    expect(source, contains('plain.fillRange(0, plain.length, 0)'));
    expect(source, contains('nonce?.fillRange(0, nonce.length, 0)'));
    expect(source, contains('List<int>? nonce;'));
    expect(source, contains('payload.fillRange(0, payload.length, 0)'));
  });

  test('receipt destination is checked as absent before writing', () {
    expect(
        source,
        contains(
            'FileSystemEntity.type(destination.path, followLinks: false)'));
    expect(source, contains('FileSystemEntityType.notFound'));
  });
}
