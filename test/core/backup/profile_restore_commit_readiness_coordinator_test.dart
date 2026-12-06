import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_restore_integrity_verifier.dart';
import 'package:my_money_manager/core/backup/profile_restore_commit_readiness_coordinator.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

class _Profiles implements RestoreProfileLookup {
  _Profiles(this.count);
  final int count;
  @override
  Future<int> countProfile(ProfileId profileId) async => count;
}

class _DatabaseKeys implements RestoreDatabaseKeyLookup {
  _DatabaseKeys({this.exists = true, this.key = const [1, 2, 3]});
  final bool exists;
  final List<int> key;
  @override
  Future<bool> hasKey(ProfileId profileId) async => exists;
  @override
  Future<List<int>> unwrapKey({
    required ProfileId profileId,
    required String verifiedMasterPassword,
  }) async =>
      List.of(key);
}

class _ReceiptKeys implements RestoreReceiptKeyLookup {
  _ReceiptKeys(this.key);
  final List<int> key;
  @override
  Future<List<int>> readKey(ProfileId profileId) async => List.of(key);
}

class _Verifier implements RestoreStagedDataVerifier {
  _Verifier(this.report);
  final BackupRestoreIntegrityReport report;
  bool called = false;
  @override
  Future<BackupRestoreIntegrityReport> verify({
    required Directory stagingDirectory,
    required ProfileId profileId,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) async {
    called = true;
    return report;
  }
}

class _Executor implements RestoreCommitExecutor {
  bool called = false;
  @override
  Future<void> execute({
    required ProfileId profileId,
    required Directory stagingDirectory,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required BackupRestoreIntegrityReport verifiedReport,
  }) async {
    called = true;
  }
}

void main() {
  const id = ProfileId('restore-readiness-profile');
  final validReport = BackupRestoreIntegrityReport(
    profileId: id,
    tableCounts: const {'accounts': 1},
    attachmentCount: 2,
    verifiedAttachmentCount: 2,
  );

  test('verifies staged data then invokes commit executor', () async {
    final verifier = _Verifier(validReport);
    final executor = _Executor();
    final coordinator = ProfileRestoreCommitReadinessCoordinator(
      profileLookup: _Profiles(1),
      databaseKeyLookup: _DatabaseKeys(key: List<int>.filled(32, 1)),
      receiptKeyLookup: _ReceiptKeys(List<int>.filled(32, 2)),
      stagedDataVerifier: verifier,
      commitExecutor: executor,
    );

    final report = await coordinator.verifyAndCommit(
      profileId: id,
      stagingDirectory: Directory.systemTemp,
      documentsDirectory: Directory.systemTemp,
      verifiedMasterPassword: 'verified password',
    );

    expect(report.attachmentCount, 2);
    expect(verifier.called, isTrue);
    expect(executor.called, isTrue);
  });

  test('rejects profile absent or duplicated in registry before key access',
      () async {
    final verifier = _Verifier(validReport);
    final executor = _Executor();
    final coordinator = ProfileRestoreCommitReadinessCoordinator(
      profileLookup: _Profiles(2),
      databaseKeyLookup: _DatabaseKeys(key: List<int>.filled(32, 1)),
      receiptKeyLookup: _ReceiptKeys(List<int>.filled(32, 2)),
      stagedDataVerifier: verifier,
      commitExecutor: executor,
    );

    await expectLater(
      coordinator.verifyAndCommit(
        profileId: id,
        stagingDirectory: Directory.systemTemp,
        documentsDirectory: Directory.systemTemp,
        verifiedMasterPassword: 'verified password',
      ),
      throwsA(isA<StateError>()),
    );
    expect(verifier.called, isFalse);
    expect(executor.called, isFalse);
  });

  test('rejects missing database key before reading receipt key', () async {
    final verifier = _Verifier(validReport);
    final executor = _Executor();
    final coordinator = ProfileRestoreCommitReadinessCoordinator(
      profileLookup: _Profiles(1),
      databaseKeyLookup: _DatabaseKeys(exists: false),
      receiptKeyLookup: _ReceiptKeys(List<int>.filled(32, 2)),
      stagedDataVerifier: verifier,
      commitExecutor: executor,
    );

    await expectLater(
      coordinator.verifyAndCommit(
        profileId: id,
        stagingDirectory: Directory.systemTemp,
        documentsDirectory: Directory.systemTemp,
        verifiedMasterPassword: 'verified password',
      ),
      throwsA(isA<StateError>()),
    );
    expect(verifier.called, isFalse);
    expect(executor.called, isFalse);
  });

  test('rejects incomplete verification report without committing', () async {
    final verifier = _Verifier(BackupRestoreIntegrityReport(
      profileId: id,
      tableCounts: const {},
      attachmentCount: 1,
      verifiedAttachmentCount: 0,
    ));
    final executor = _Executor();
    final coordinator = ProfileRestoreCommitReadinessCoordinator(
      profileLookup: _Profiles(1),
      databaseKeyLookup: _DatabaseKeys(key: List<int>.filled(32, 1)),
      receiptKeyLookup: _ReceiptKeys(List<int>.filled(32, 2)),
      stagedDataVerifier: verifier,
      commitExecutor: executor,
    );

    await expectLater(
      coordinator.verifyAndCommit(
        profileId: id,
        stagingDirectory: Directory.systemTemp,
        documentsDirectory: Directory.systemTemp,
        verifiedMasterPassword: 'verified password',
      ),
      throwsA(isA<StateError>()),
    );
    expect(executor.called, isFalse);
  });

  test('rejects wrong-profile verification report without committing',
      () async {
    final verifier = _Verifier(BackupRestoreIntegrityReport(
      profileId: const ProfileId('another-profile'),
      tableCounts: const {},
      attachmentCount: 0,
      verifiedAttachmentCount: 0,
    ));
    final executor = _Executor();
    final coordinator = ProfileRestoreCommitReadinessCoordinator(
      profileLookup: _Profiles(1),
      databaseKeyLookup: _DatabaseKeys(key: List<int>.filled(32, 1)),
      receiptKeyLookup: _ReceiptKeys(List<int>.filled(32, 2)),
      stagedDataVerifier: verifier,
      commitExecutor: executor,
    );

    await expectLater(
      coordinator.verifyAndCommit(
        profileId: id,
        stagingDirectory: Directory.systemTemp,
        documentsDirectory: Directory.systemTemp,
        verifiedMasterPassword: 'verified password',
      ),
      throwsA(isA<StateError>()),
    );
    expect(executor.called, isFalse);
  });
}
