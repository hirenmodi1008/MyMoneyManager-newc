import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_restore_integrity_verifier.dart';
import 'package:my_money_manager/core/backup/profile_restore_execution_coordinator.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

class _Lifecycle implements RestoreSessionLifecycle {
  @override
  List<ProfileId> openProfileIds = const [];
  bool closed = false;
  bool failClose = false;

  @override
  Future<void> closeAll() async {
    closed = true;
    if (failClose) throw StateError('injected close failure');
    openProfileIds = const [];
  }
}

class _Committer implements ProfileRestoreCommitter {
  List<int>? databaseKeyReference;
  List<int>? receiptKeyReference;
  bool fail = false;

  @override
  Future<void> commit({
    required ProfileId profileId,
    required Directory stagingDirectory,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required BackupRestoreIntegrityReport verifiedReport,
  }) async {
    databaseKeyReference = databaseKey;
    receiptKeyReference = receiptKey;
    if (fail) throw StateError('injected commit failure');
  }
}

void main() {
  const profileId = ProfileId('key-zeroization-profile');
  final report = BackupRestoreIntegrityReport(
    profileId: profileId,
    tableCounts: const {'accounts': 1},
    attachmentCount: 0,
    verifiedAttachmentCount: 0,
  );

  Future<void> run(
      {required _Lifecycle lifecycle, required _Committer committer}) {
    return ProfileRestoreExecutionCoordinator(
      sessionLifecycle: lifecycle,
      committer: committer,
    ).execute(
      profileId: profileId,
      stagingDirectory: Directory.systemTemp,
      documentsDirectory: Directory.systemTemp,
      databaseKey: List<int>.filled(32, 0x41),
      receiptKey: List<int>.filled(32, 0x52),
      verifiedReport: report,
    );
  }

  test('zeroizes transient key buffers after successful commit', () async {
    final committer = _Committer();
    await run(lifecycle: _Lifecycle(), committer: committer);
    expect(committer.databaseKeyReference, isNotNull);
    expect(committer.receiptKeyReference, isNotNull);
    expect(committer.databaseKeyReference, everyElement(0));
    expect(committer.receiptKeyReference, everyElement(0));
  });

  test('zeroizes transient key buffers when commit throws', () async {
    final committer = _Committer()..fail = true;
    await expectLater(
      run(lifecycle: _Lifecycle(), committer: committer),
      throwsA(isA<StateError>()),
    );
    expect(committer.databaseKeyReference, everyElement(0));
    expect(committer.receiptKeyReference, everyElement(0));
  });

  test('zeroizes transient key buffers when session close fails', () async {
    final lifecycle = _Lifecycle()
      ..openProfileIds = [profileId]
      ..failClose = true;
    final committer = _Committer();
    await expectLater(
      run(lifecycle: lifecycle, committer: committer),
      throwsA(isA<StateError>()),
    );
    expect(committer.databaseKeyReference, isNull);
    expect(committer.receiptKeyReference, isNull);
  });
}
