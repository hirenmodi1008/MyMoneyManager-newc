import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_restore_commit_coordinator.dart';
import 'package:my_money_manager/core/backup/backup_restore_integrity_verifier.dart';
import 'package:my_money_manager/core/backup/restore_rollback_crypto_authenticator.dart';
import 'package:my_money_manager/core/database/sqlcipher_profile_database_factory.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

class _FakeDatabaseFactory extends SqlCipherProfileDatabaseFactory {
  _FakeDatabaseFactory(this.databasePath, {this.failNextRestore = false});
  final String databasePath;
  bool failNextRestore;

  @override
  Future<bool> databaseFileExists(ProfileId profileId) async =>
      File(databasePath).exists();

  @override
  Future<void> exportClosedEncryptedDatabase({
    required ProfileId profileId,
    required String destinationPath,
  }) async {
    await File(databasePath).copy(destinationPath);
  }

  @override
  Future<void> restoreEncryptedDatabase({
    required ProfileId profileId,
    required String sourcePath,
    required List<int> databaseKey,
  }) async {
    if (failNextRestore) {
      failNextRestore = false;
      throw StateError('Injected database installation failure.');
    }
    await File(sourcePath).copy(databasePath);
  }

  @override
  Future<void> delete(ProfileId profileId) async {
    final file = File(databasePath);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<String> databaseFilePathForRecovery(ProfileId profileId) async =>
      databasePath;
}

class _FakeAuthenticator extends RestoreRollbackCryptoAuthenticator {
  _FakeAuthenticator(this.authenticated, this.counts);
  final bool authenticated;
  final Map<String, int> counts;

  @override
  Future<RestoreRollbackAuthenticationReport> authenticate({
    required ProfileId expectedProfileId,
    required String rollbackDatabasePath,
    required String rollbackReceiptDirectoryPath,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) async =>
      RestoreRollbackAuthenticationReport(
        profileId: expectedProfileId,
        databaseIntegrityPassed: authenticated,
        foreignKeyCheckPassed: authenticated,
        attachmentCount: 1,
        authenticatedReceiptCount: authenticated ? 1 : 0,
        tableCounts: counts,
      );
}

class _FixedReportAuthenticator extends RestoreRollbackCryptoAuthenticator {
  _FixedReportAuthenticator(this.report);
  final RestoreRollbackAuthenticationReport report;

  @override
  Future<RestoreRollbackAuthenticationReport> authenticate({
    required ProfileId expectedProfileId,
    required String rollbackDatabasePath,
    required String rollbackReceiptDirectoryPath,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) async =>
      report;
}

void main() {
  late Directory root;
  late Directory stage;
  late Directory documents;
  late File liveDatabase;
  const profileId = ProfileId('profile-live-check');
  const counts = <String, int>{'accounts': 2, 'transaction_attachments': 1};

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mmm-restore-live-auth-');
    stage = Directory('${root.path}/restore_profile.stage');
    documents = Directory('${root.path}/documents');
    await stage.create();
    await documents.create();
    liveDatabase = File('${root.path}/live.db');
    await liveDatabase.writeAsBytes([1, 1, 1]);
    final stagedDb = File('${stage.path}/profile.db');
    await stagedDb.writeAsBytes([2, 2, 2]);
    final stagedReceipts = Directory(
      '${stage.path}/private_receipts/${profileId.value}',
    );
    await stagedReceipts.create(recursive: true);
    await File('${stagedReceipts.path}/receipt.enc').writeAsBytes([9]);
    final oldReceipts = Directory(
      '${documents.path}/private_receipts/${profileId.value}',
    );
    await oldReceipts.create(recursive: true);
    await File('${oldReceipts.path}/old.enc').writeAsBytes([7]);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test(
      'successful commit authenticates live generation before deleting rollback',
      () async {
    final coordinator = BackupRestoreCommitCoordinator(
      databaseFactory: _FakeDatabaseFactory(liveDatabase.path),
      liveAuthenticator: _FakeAuthenticator(true, counts),
    );
    await coordinator.commit(
      profileId: profileId,
      stagingDirectory: stage,
      documentsDirectory: documents,
      databaseKey: List<int>.filled(32, 1),
      receiptKey: List<int>.filled(32, 2),
      verifiedReport: const BackupRestoreIntegrityReport(
        profileId: profileId,
        tableCounts: counts,
        attachmentCount: 1,
        verifiedAttachmentCount: 1,
      ),
    );

    expect(await liveDatabase.readAsBytes(), [2, 2, 2]);
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/receipt.enc')
          .exists(),
      isTrue,
    );
    expect(
      await File('${root.path}/restore_commit_${profileId.value}.json')
          .exists(),
      isFalse,
    );
    expect(
      await File('${root.path}/previous_profile_${profileId.value}.db')
          .exists(),
      isFalse,
    );
  });

  test('live authentication failure restores previous database and receipts',
      () async {
    final coordinator = BackupRestoreCommitCoordinator(
      databaseFactory: _FakeDatabaseFactory(liveDatabase.path),
      liveAuthenticator: _FakeAuthenticator(false, counts),
    );
    await expectLater(
      coordinator.commit(
        profileId: profileId,
        stagingDirectory: stage,
        documentsDirectory: documents,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
        verifiedReport: const BackupRestoreIntegrityReport(
          profileId: profileId,
          tableCounts: counts,
          attachmentCount: 1,
          verifiedAttachmentCount: 1,
        ),
      ),
      throwsStateError,
    );

    expect(await liveDatabase.readAsBytes(), [1, 1, 1]);
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/old.enc')
          .exists(),
      isTrue,
    );
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/receipt.enc')
          .exists(),
      isFalse,
    );
  });

  test('live table-count mismatch rolls back database and receipt generation',
      () async {
    final coordinator = BackupRestoreCommitCoordinator(
      databaseFactory: _FakeDatabaseFactory(liveDatabase.path),
      liveAuthenticator: _FixedReportAuthenticator(
        RestoreRollbackAuthenticationReport(
          profileId: profileId,
          databaseIntegrityPassed: true,
          foreignKeyCheckPassed: true,
          attachmentCount: 1,
          authenticatedReceiptCount: 1,
          tableCounts: const {'accounts': 999, 'transaction_attachments': 1},
        ),
      ),
    );

    await expectLater(
      coordinator.commit(
        profileId: profileId,
        stagingDirectory: stage,
        documentsDirectory: documents,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
        verifiedReport: const BackupRestoreIntegrityReport(
          profileId: profileId,
          tableCounts: counts,
          attachmentCount: 1,
          verifiedAttachmentCount: 1,
        ),
      ),
      throwsStateError,
    );

    expect(await liveDatabase.readAsBytes(), [1, 1, 1]);
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/old.enc')
          .exists(),
      isTrue,
    );
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/receipt.enc')
          .exists(),
      isFalse,
    );
  });

  test('wrong-profile verification report is rejected before live files change',
      () async {
    const otherProfile = ProfileId('profile-other');
    final coordinator = BackupRestoreCommitCoordinator(
      databaseFactory: _FakeDatabaseFactory(liveDatabase.path),
      liveAuthenticator: _FakeAuthenticator(true, counts),
    );

    await expectLater(
      coordinator.commit(
        profileId: profileId,
        stagingDirectory: stage,
        documentsDirectory: documents,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
        verifiedReport: const BackupRestoreIntegrityReport(
          profileId: otherProfile,
          tableCounts: counts,
          attachmentCount: 1,
          verifiedAttachmentCount: 1,
        ),
      ),
      throwsStateError,
    );

    expect(await liveDatabase.readAsBytes(), [1, 1, 1]);
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/old.enc')
          .exists(),
      isTrue,
    );
    expect(
      await File('${root.path}/restore_commit_${profileId.value}.json')
          .exists(),
      isFalse,
    );
  });

  test(
      'invalid key length is rejected before preserving or replacing live data',
      () async {
    final coordinator = BackupRestoreCommitCoordinator(
      databaseFactory: _FakeDatabaseFactory(liveDatabase.path),
      liveAuthenticator: _FakeAuthenticator(true, counts),
    );

    await expectLater(
      coordinator.commit(
        profileId: profileId,
        stagingDirectory: stage,
        documentsDirectory: documents,
        databaseKey: List<int>.filled(31, 1),
        receiptKey: List<int>.filled(32, 2),
        verifiedReport: const BackupRestoreIntegrityReport(
          profileId: profileId,
          tableCounts: counts,
          attachmentCount: 1,
          verifiedAttachmentCount: 1,
        ),
      ),
      throwsStateError,
    );

    expect(await liveDatabase.readAsBytes(), [1, 1, 1]);
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/old.enc')
          .exists(),
      isTrue,
    );
  });

  test(
      'database installation failure restores old receipts and retains recovery artifacts',
      () async {
    final coordinator = BackupRestoreCommitCoordinator(
      databaseFactory: _FakeDatabaseFactory(
        liveDatabase.path,
        failNextRestore: true,
      ),
      liveAuthenticator: _FakeAuthenticator(true, counts),
    );

    await expectLater(
      coordinator.commit(
        profileId: profileId,
        stagingDirectory: stage,
        documentsDirectory: documents,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
        verifiedReport: const BackupRestoreIntegrityReport(
          profileId: profileId,
          tableCounts: counts,
          attachmentCount: 1,
          verifiedAttachmentCount: 1,
        ),
      ),
      throwsStateError,
    );

    expect(await liveDatabase.readAsBytes(), [1, 1, 1]);
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/old.enc')
          .exists(),
      isTrue,
    );
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/receipt.enc')
          .exists(),
      isFalse,
    );
    expect(
      await File('${root.path}/restore_commit_${profileId.value}.json')
          .exists(),
      isTrue,
    );
    expect(
      await File('${root.path}/previous_profile_${profileId.value}.db')
          .exists(),
      isTrue,
    );
  });

  test('missing staged receipts are rejected before live files change',
      () async {
    await Directory(
      '${stage.path}/private_receipts/${profileId.value}',
    ).delete(recursive: true);
    final coordinator = BackupRestoreCommitCoordinator(
      databaseFactory: _FakeDatabaseFactory(liveDatabase.path),
      liveAuthenticator: _FakeAuthenticator(true, counts),
    );

    await expectLater(
      coordinator.commit(
        profileId: profileId,
        stagingDirectory: stage,
        documentsDirectory: documents,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
        verifiedReport: const BackupRestoreIntegrityReport(
          profileId: profileId,
          tableCounts: counts,
          attachmentCount: 1,
          verifiedAttachmentCount: 1,
        ),
      ),
      throwsStateError,
    );

    expect(await liveDatabase.readAsBytes(), [1, 1, 1]);
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/old.enc')
          .exists(),
      isTrue,
    );
    expect(
      await File('${root.path}/restore_commit_${profileId.value}.json')
          .exists(),
      isFalse,
    );
  });

  test('symbolic link in staged receipts is rejected and old receipts restored',
      () async {
    final stagedReceipts = Directory(
      '${stage.path}/private_receipts/${profileId.value}',
    );
    final externalFile = File('${root.path}/outside.enc');
    await externalFile.writeAsBytes([8, 8, 8]);
    await File('${stagedReceipts.path}/receipt.enc').delete();
    await Link('${stagedReceipts.path}/linked-receipt.enc')
        .create(externalFile.path);

    final coordinator = BackupRestoreCommitCoordinator(
      databaseFactory: _FakeDatabaseFactory(liveDatabase.path),
      liveAuthenticator: _FakeAuthenticator(true, counts),
    );

    await expectLater(
      coordinator.commit(
        profileId: profileId,
        stagingDirectory: stage,
        documentsDirectory: documents,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
        verifiedReport: const BackupRestoreIntegrityReport(
          profileId: profileId,
          tableCounts: counts,
          attachmentCount: 1,
          verifiedAttachmentCount: 1,
        ),
      ),
      throwsStateError,
    );

    expect(await liveDatabase.readAsBytes(), [1, 1, 1]);
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/old.enc')
          .exists(),
      isTrue,
    );
    expect(
      await File(
              '${documents.path}/private_receipts/${profileId.value}/receipt.enc')
          .exists(),
      isFalse,
    );
    expect(await externalFile.readAsBytes(), [8, 8, 8]);
    expect(
      await File('${root.path}/restore_commit_${profileId.value}.json')
          .exists(),
      isTrue,
    );
  });
}
