import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_restore_integrity_verifier.dart';
import 'package:my_money_manager/core/backup/profile_restore_execution_coordinator.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

class _SessionLifecycle implements RestoreSessionLifecycle {
  _SessionLifecycle({this.remaining = const []});
  List<ProfileId> remaining;
  bool closed = false;
  bool failClose = false;

  @override
  List<ProfileId> get openProfileIds => remaining;

  @override
  Future<void> closeAll() async {
    closed = true;
    if (failClose) throw StateError('close failed');
    remaining = [];
  }
}

class _Committer implements ProfileRestoreCommitter {
  bool called = false;
  bool sessionWasClosed = false;
  List<int>? receivedDatabaseKey;
  List<int>? receivedReceiptKey;
  requiredNever() {}

  @override
  Future<void> commit({
    required ProfileId profileId,
    required Directory stagingDirectory,
    required Directory documentsDirectory,
    required List<int> databaseKey,
    required List<int> receiptKey,
    required BackupRestoreIntegrityReport verifiedReport,
  }) async {
    called = true;
    receivedDatabaseKey = List.of(databaseKey);
    receivedReceiptKey = List.of(receiptKey);
  }
}

void main() {
  const id = ProfileId('restore-execution-profile');
  final report = BackupRestoreIntegrityReport(
    profileId: id,
    tableCounts: const {'accounts': 1},
    attachmentCount: 0,
    verifiedAttachmentCount: 0,
  );

  test('closes sessions before invoking restore committer', () async {
    final session = _SessionLifecycle(remaining: [id]);
    final committer = _Committer();
    final coordinator = ProfileRestoreExecutionCoordinator(
      sessionLifecycle: session,
      committer: committer,
    );

    await coordinator.execute(
      profileId: id,
      stagingDirectory: Directory.systemTemp,
      documentsDirectory: Directory.systemTemp,
      databaseKey: List<int>.filled(32, 1),
      receiptKey: List<int>.filled(32, 2),
      verifiedReport: report,
    );

    expect(session.closed, isTrue);
    expect(session.openProfileIds, isEmpty);
    expect(committer.called, isTrue);
  });

  test('blocks commit when session close leaves an open handle', () async {
    final session = _SessionLifecycle(remaining: [id]);
    session.failClose = true;
    final committer = _Committer();
    final coordinator = ProfileRestoreExecutionCoordinator(
      sessionLifecycle: session,
      committer: committer,
    );

    await expectLater(
      coordinator.execute(
        profileId: id,
        stagingDirectory: Directory.systemTemp,
        documentsDirectory: Directory.systemTemp,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
        verifiedReport: report,
      ),
      throwsA(isA<StateError>()),
    );
    expect(committer.called, isFalse);
  });

  test('blocks commit when a handle remains after closeAll', () async {
    final session = _SessionLifecycle(remaining: [id]);
    final committer = _Committer();
    // This fake intentionally reports an open handle after closeAll.
    session.failClose = false;
    session.remaining = [id];
    final lifecycle = _PersistentOpenLifecycle(session);
    final coordinator = ProfileRestoreExecutionCoordinator(
      sessionLifecycle: lifecycle,
      committer: committer,
    );

    await expectLater(
      coordinator.execute(
        profileId: id,
        stagingDirectory: Directory.systemTemp,
        documentsDirectory: Directory.systemTemp,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
        verifiedReport: report,
      ),
      throwsA(isA<StateError>()),
    );
    expect(committer.called, isFalse);
  });

  test('rejects incomplete or wrong-profile verification report', () async {
    final session = _SessionLifecycle();
    final committer = _Committer();
    final coordinator = ProfileRestoreExecutionCoordinator(
      sessionLifecycle: session,
      committer: committer,
    );

    await expectLater(
      coordinator.execute(
        profileId: id,
        stagingDirectory: Directory.systemTemp,
        documentsDirectory: Directory.systemTemp,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
        verifiedReport: BackupRestoreIntegrityReport(
          profileId: const ProfileId('different-profile'),
          tableCounts: const {},
          attachmentCount: 1,
          verifiedAttachmentCount: 0,
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(session.closed, isFalse);
    expect(committer.called, isFalse);
  });
}

class _PersistentOpenLifecycle implements RestoreSessionLifecycle {
  _PersistentOpenLifecycle(this.delegate);
  final _SessionLifecycle delegate;

  @override
  Future<void> closeAll() async {
    delegate.closed = true;
    // Simulates a database handle that the lifecycle controller could not close.
  }

  @override
  List<ProfileId> get openProfileIds => delegate.remaining;
}
