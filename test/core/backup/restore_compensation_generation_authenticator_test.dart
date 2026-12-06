import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_authenticator.dart';
import 'package:my_money_manager/core/backup/restore_recovery_marker_reconciler.dart';
import 'package:my_money_manager/core/backup/restore_rollback_crypto_authenticator.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

class _FakeAuthenticator extends RestoreRollbackCryptoAuthenticator {
  int calls = 0;
  int attachmentCount = 2;
  int authenticatedReceiptCount = 2;

  @override
  Future<RestoreRollbackAuthenticationReport> authenticate({
    required ProfileId expectedProfileId,
    required String rollbackDatabasePath,
    required String rollbackReceiptDirectoryPath,
    required List<int> databaseKey,
    required List<int> receiptKey,
  }) async {
    calls++;
    return RestoreRollbackAuthenticationReport(
      profileId: expectedProfileId,
      databaseIntegrityPassed: true,
      foreignKeyCheckPassed: true,
      attachmentCount: attachmentCount,
      authenticatedReceiptCount: authenticatedReceiptCount,
      tableCounts: const {'money_transactions': 4},
    );
  }
}

void main() {
  group('compensation generation authentication orchestration', () {
    late Directory temporaryRoot;
    late Directory stagingRoot;
    late Directory documentsDirectory;
    late Directory liveReceipts;
    late Directory preservedReceipts;
    late File marker;
    late File originalJournal;
    late File liveDatabase;
    late File preservedDatabase;
    late _FakeAuthenticator fakeAuthenticator;

    setUp(() async {
      temporaryRoot = await Directory.systemTemp.createTemp(
        'compensation-generation-auth-',
      );
      stagingRoot = Directory('${temporaryRoot.path}/staging');
      documentsDirectory = Directory('${temporaryRoot.path}/documents');
      await stagingRoot.create();
      await documentsDirectory.create();
      liveReceipts = Directory(
        '${documentsDirectory.path}/private_receipts/profile-1',
      );
      preservedReceipts = Directory(
        '${liveReceipts.path}.recovery-12345.displaced',
      );
      await liveReceipts.create(recursive: true);
      await preservedReceipts.create(recursive: true);
      liveDatabase = File('${temporaryRoot.path}/live.db');
      preservedDatabase = File('${stagingRoot.path}/recovery_current_12345.db');
      await liveDatabase.writeAsString('live');
      await preservedDatabase.writeAsString('preserved');
      originalJournal = File(
        '${stagingRoot.path}/restore_commit_profile-1.json',
      );
      await originalJournal.writeAsString('{}');
      marker = File(
        '${stagingRoot.path}/restore_compensation_profile-1_12345.json',
      );
      await marker.writeAsString('''{
        "v": 1,
        "profile_id": "profile-1",
        "status": "compensation_in_progress",
        "original_journal_path": "${originalJournal.path}",
        "preserved_current_database_path": "${preservedDatabase.path}",
        "preserved_current_receipts_path": "${preservedReceipts.path}",
        "planned_compensations": ["restore_preserved_current_database"]
      }''', flush: true);
      fakeAuthenticator = _FakeAuthenticator();
    });

    tearDown(() async {
      if (await temporaryRoot.exists()) {
        await temporaryRoot.delete(recursive: true);
      }
    });

    RecoveryMarkerItem item() => RecoveryMarkerItem(
          profileId: const ProfileId('profile-1'),
          status: RecoveryMarkerStatus.compensationNeedsManualReview,
          markerPath: marker.path,
          originalJournalPath: originalJournal.path,
          preservedCurrentDatabasePath: null,
          preservedCurrentReceiptsPath: null,
          verifiedAttachmentCount: null,
          verifiedTableCounts: const {},
          explanation: 'manual review',
        );

    test('authenticates live and preserved current pairs independently',
        () async {
      final planner = RestoreCompensationGenerationAuthenticator(
        databasePathResolver: (_) async => liveDatabase.path,
        authenticator: fakeAuthenticator,
      );
      final results = await planner.authenticateCandidates(
        item: item(),
        stagingRoot: stagingRoot,
        documentsDirectory: documentsDirectory,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
      );

      expect(results, hasLength(2));
      expect(results.every((r) => r.fullyAuthenticated), isTrue);
      expect(fakeAuthenticator.calls, 2);
      expect(results.first.kind, CompensationGenerationKind.liveGeneration);
      expect(
        results.last.kind,
        CompensationGenerationKind.preservedCurrentGeneration,
      );
      expect(results.last.authenticatedReceiptCount, 2);
    });

    test('does not attempt preserved pair when journal lacks either path',
        () async {
      await marker.writeAsString('''{
        "v": 1,
        "profile_id": "profile-1",
        "status": "compensation_in_progress",
        "original_journal_path": "${originalJournal.path}",
        "preserved_current_database_path": "${preservedDatabase.path}",
        "preserved_current_receipts_path": null,
        "planned_compensations": ["restore_preserved_current_database"]
      }''', flush: true);
      final planner = RestoreCompensationGenerationAuthenticator(
        databasePathResolver: (_) async => liveDatabase.path,
        authenticator: fakeAuthenticator,
      );
      final results = await planner.authenticateCandidates(
        item: item(),
        stagingRoot: stagingRoot,
        documentsDirectory: documentsDirectory,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
      );

      expect(results.last.status, CompensationGenerationStatus.unavailable);
      expect(fakeAuthenticator.calls, 1);
    });

    test('rejects rollback report when attachment and receipt counts differ',
        () async {
      fakeAuthenticator.attachmentCount = 3;
      fakeAuthenticator.authenticatedReceiptCount = 2;
      final planner = RestoreCompensationGenerationAuthenticator(
        databasePathResolver: (_) async => liveDatabase.path,
        authenticator: fakeAuthenticator,
      );

      final results = await planner.authenticateCandidates(
        item: item(),
        stagingRoot: stagingRoot,
        documentsDirectory: documentsDirectory,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
      );

      expect(results.first.status,
          CompensationGenerationStatus.authenticationFailed);
      expect(results.first.attachmentCount, isNull);
      expect(results.first.authenticatedReceiptCount, isNull);
    });

    test('rejects preserved paths outside their generated locations', () async {
      await marker.writeAsString('''{
        "v": 1,
        "profile_id": "profile-1",
        "status": "compensation_in_progress",
        "original_journal_path": "${originalJournal.path}",
        "preserved_current_database_path": "${temporaryRoot.path}/outside.db",
        "preserved_current_receipts_path": "${preservedReceipts.path}",
        "planned_compensations": ["restore_preserved_current_database"]
      }''', flush: true);
      final planner = RestoreCompensationGenerationAuthenticator(
        databasePathResolver: (_) async => liveDatabase.path,
        authenticator: fakeAuthenticator,
      );

      await expectLater(
        planner.authenticateCandidates(
          item: item(),
          stagingRoot: stagingRoot,
          documentsDirectory: documentsDirectory,
          databaseKey: List<int>.filled(32, 1),
          receiptKey: List<int>.filled(32, 2),
        ),
        throwsFormatException,
      );
      expect(fakeAuthenticator.calls, 0);
    });
  });
}
