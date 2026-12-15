import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_archive_builder.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_archive_extraction_stager.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_installation_transaction_preparation.dart';
import 'package:my_money_manager/core/backup/restore_compensation_transaction_preflight.dart';
import 'package:my_money_manager/core/backup/restore_rollback_receipt_inventory.dart';

void main() {
  late Directory temporary;
  late Directory receipts;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('mmmrcpt1_builder_');
    receipts = Directory('${temporary.path}/selected_receipts');
    await Directory('${receipts.path}/2026/12').create(recursive: true);
    await File('${receipts.path}/2026/12/receipt.bin').writeAsBytes(
      List<int>.generate(64, (index) => index),
      flush: true,
    );
  });

  tearDown(() async {
    if (await temporary.exists()) {
      await temporary.delete(recursive: true);
    }
  });

  test('writes the exact MMMRCPT1 format from the fingerprinted source', () async {
    final inventory = await RestoreRollbackReceiptInventoryBuilder().build(receipts);
    final expected = await _fingerprint(receipts, inventory);
    final archive = File('${temporary.path}/selected_receipts.stage');

    final report = await RestoreCompensationSelectedReceiptsArchiveBuilder().build(
      profileId: 'profile_123',
      transactionFileName: 'profile_123.txn.jsonl',
      selectedReceiptDirectory: receipts,
      destinationArchive: archive,
      expectedFingerprint: expected,
    );

    expect(report.verified, isTrue);
    expect(report.profileId, 'profile_123');
    expect(report.transactionFileName, 'profile_123.txn.jsonl');
    expect(report.receiptFileCount, 1);
    expect(report.receiptTotalBytes, 64);
    expect(report.canReplaceCanonicalReceiptDirectory, isFalse);

    final bytes = await archive.readAsBytes();
    expect(utf8.decode(bytes.sublist(0, 8)), 'MMMRCPT1');
    final view = ByteData.sublistView(bytes);
    expect(view.getUint32(8, Endian.big), 1);
    final pathLength = view.getUint32(12, Endian.big);
    final fileLength = view.getUint64(16, Endian.big);
    expect(utf8.decode(bytes.sublist(24, 24 + pathLength)), '2026/12/receipt.bin');
    expect(fileLength, 64);
    expect(
      bytes.sublist(24 + pathLength),
      List<int>.generate(64, (index) => index),
    );
    expect(report.archiveLength, bytes.length);
  });

  test('archive output is accepted by the existing MMMRCPT1 extraction stager', () async {
    final inventory = await RestoreRollbackReceiptInventoryBuilder().build(receipts);
    final expected = await _fingerprint(receipts, inventory);
    final stagingRoot = Directory('${temporary.path}/native_staging');
    await stagingRoot.create();
    final archive = File('${stagingRoot.path}/token_selected_receipts.stage');
    final built = await RestoreCompensationSelectedReceiptsArchiveBuilder().build(
      profileId: 'profile_123',
      transactionFileName: 'profile_123.txn.jsonl',
      selectedReceiptDirectory: receipts,
      destinationArchive: archive,
      expectedFingerprint: expected,
    );
    final canonicalReceipts = '${temporary.path}/canonical_receipts';
    const planDigest = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    const authorizationDigest = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
    const preflightDigest = 'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';
    const journalDigest = 'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd';
    final preparationCanonical = [
      'profile_123',
      'profile_123.txn.jsonl',
      planDigest,
      authorizationDigest,
      preflightDigest,
      journalDigest,
      archive.absolute.path,
      built.archiveLength.toString(),
      built.archiveSha256,
      'MMMRCPT1',
      built.receiptFileCount.toString(),
      built.receiptTotalBytes.toString(),
      Directory(canonicalReceipts).absolute.path,
      stagingRoot.absolute.path,
    ].join('\\n');
    final preparationDigest = _hex(
      (await Sha256().hash(preparationCanonical.codeUnits)).bytes,
    );
    final preparation = SelectedReceiptsInstallationTransactionPreparation(
      profileId: 'profile_123',
      transactionFileName: 'profile_123.txn.jsonl',
      transactionPlanSha256: planDigest,
      authorizationSha256: authorizationDigest,
      preflightEvidenceSha256: preflightDigest,
      journalIntentSha256: journalDigest,
      stagedArchivePath: archive.absolute.path,
      stagedArchiveLength: built.archiveLength,
      stagedArchiveSha256: built.archiveSha256,
      expectedArchiveFormat: 'MMMRCPT1',
      expectedArchiveEntryCount: built.receiptFileCount,
      expectedArchiveTotalBytes: built.receiptTotalBytes,
      canonicalReceiptDirectoryPath: Directory(canonicalReceipts).absolute.path,
      stagingDirectoryPath: stagingRoot.absolute.path,
      preparationDigest: preparationDigest,
    );

    final extracted = await RestoreCompensationSelectedReceiptsArchiveExtractionStager()
        .extractToPrivateStaging(
      preparation: preparation,
      stagingToken: 'token',
    );
    expect(extracted.verified, isTrue);
    expect(extracted.profileId, 'profile_123');
    expect(extracted.transactionFileName, 'profile_123.txn.jsonl');
    expect(extracted.receiptFileCount, built.receiptFileCount);
    expect(extracted.receiptTotalBytes, built.receiptTotalBytes);
    expect(
      await File('${extracted.extractionDirectoryPath}/2026/12/receipt.bin')
          .readAsBytes(),
      List<int>.generate(64, (index) => index),
    );
  });

  test('rejects a source that no longer matches the selected fingerprint', () async {
    final inventory = await RestoreRollbackReceiptInventoryBuilder().build(receipts);
    final expected = await _fingerprint(receipts, inventory);
    await File('${receipts.path}/2026/12/receipt.bin').writeAsBytes(
      List<int>.generate(65, (index) => index),
      flush: true,
    );
    final archive = File('${temporary.path}/mismatch.stage');

    await expectLater(
      RestoreCompensationSelectedReceiptsArchiveBuilder().build(
        profileId: 'profile_123',
        transactionFileName: 'profile_123.txn.jsonl',
        selectedReceiptDirectory: receipts,
        destinationArchive: archive,
        expectedFingerprint: expected,
      ),
      throwsStateError,
    );
    expect(await archive.exists(), isFalse);
  });

  test('rejects archive output inside the selected receipt tree', () async {
    final inventory = await RestoreRollbackReceiptInventoryBuilder().build(receipts);
    final expected = await _fingerprint(receipts, inventory);
    final archive = File('${receipts.path}/inside.stage');

    await expectLater(
      RestoreCompensationSelectedReceiptsArchiveBuilder().build(
        profileId: 'profile_123',
        transactionFileName: 'profile_123.txn.jsonl',
        selectedReceiptDirectory: receipts,
        destinationArchive: archive,
        expectedFingerprint: expected,
      ),
      throwsStateError,
    );
    expect(await archive.exists(), isFalse);
  });
}

String _hex(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

Future<CompensationArtifactFingerprint> _fingerprint(
  Directory receipts,
  RestoreReceiptInventory inventory,
) async {
  final sink = Sha256().newHashSink();
  for (final record in inventory.records) {
    sink.add(utf8.encode(
      '${record.relativePath}\\u0000${record.length}\\u0000${record.sha256}\\n',
    ));
  }
  sink.close();
  final digest = await sink.hash();
  final hex = digest.bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return CompensationArtifactFingerprint(
    databasePath: '/unused/database.db',
    databaseLength: 1,
    databaseSha256: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    receiptDirectoryPath: receipts.path,
    receiptFileCount: inventory.fileCount,
    receiptTotalBytes: inventory.totalBytes,
    receiptManifestSha256: hex,
  );
}
