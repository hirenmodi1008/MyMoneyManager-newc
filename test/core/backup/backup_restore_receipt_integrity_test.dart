import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_restore_integrity_verifier.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  late Directory temp;
  final profile = ProfileId('profile-receipt-test');
  final transactionId = 'transaction-123';
  final key = List<int>.generate(32, (index) => index + 7);
  const relativePath =
      'private_receipts/profile-receipt-test/transaction-123/receipt.enc';
  final cipher = AesGcm.with256bits();

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('mmm-receipt-integrity-');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  Future<List<int>> encryptedReceipt({
    List<int>? encryptionKey,
    String? aadProfile,
    String? aadTransaction,
  }) async {
    final nonce = List<int>.generate(12, (index) => index + 1);
    final box = await cipher.encrypt(
      [10, 20, 30, 40],
      secretKey: SecretKey(encryptionKey ?? key),
      nonce: nonce,
      aad: utf8.encode(
        '${aadProfile ?? profile.value}|${aadTransaction ?? transactionId}',
      ),
    );
    return [...box.nonce, ...box.cipherText, ...box.mac.bytes];
  }

  Future<void> writeReceipt(List<int> bytes) async {
    final file = File('${temp.path}/$relativePath');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
  }

  Future<void> verify({List<int>? receiptKey, String? path}) {
    return verifyEncryptedBackupReceiptFile(
      stagingDirectory: temp,
      relativePath: path ?? relativePath,
      expectedProfileId: profile,
      transactionId: transactionId,
      receiptKey: receiptKey ?? key,
    );
  }

  test('accepts an existing receipt with valid AES-GCM authentication',
      () async {
    await writeReceipt(await encryptedReceipt());
    await expectLater(verify(), completes);
  });

  test('rejects a missing referenced receipt', () async {
    await expectLater(verify(), throwsA(isA<StateError>()));
  });

  test('rejects a truncated receipt envelope', () async {
    await writeReceipt(List<int>.filled(27, 1));
    await expectLater(verify(), throwsA(isA<StateError>()));
  });

  test('rejects a receipt with modified authentication tag', () async {
    final bytes = await encryptedReceipt();
    bytes[bytes.length - 1] ^= 0x01;
    await writeReceipt(bytes);
    await expectLater(verify(), throwsA(isA<StateError>()));
  });

  test('rejects a receipt encrypted with a different key', () async {
    final otherKey = List<int>.filled(32, 99);
    await writeReceipt(await encryptedReceipt(encryptionKey: otherKey));
    await expectLater(verify(), throwsA(isA<StateError>()));
  });

  test('rejects a receipt authenticated for a different transaction', () async {
    await writeReceipt(
        await encryptedReceipt(aadTransaction: 'another-transaction'));
    await expectLater(verify(), throwsA(isA<StateError>()));
  });

  test('rejects a receipt authenticated for a different profile', () async {
    await writeReceipt(await encryptedReceipt(aadProfile: 'another-profile'));
    await expectLater(verify(), throwsA(isA<StateError>()));
  });

  test('rejects invalid receipt key length', () async {
    await expectLater(
      verify(receiptKey: [1, 2, 3]),
      throwsArgumentError,
    );
  });

  test('rejects unsafe receipt paths before reading files', () async {
    await expectLater(
      verify(path: '../outside.enc'),
      throwsA(isA<StateError>()),
    );
  });
}
