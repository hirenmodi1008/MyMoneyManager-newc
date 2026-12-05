import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_recovery_review.dart';
import 'package:my_money_manager/core/backup/restore_recovery_marker_reconciler.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  group('compensation recovery review planner', () {
    late Directory temporaryRoot;
    late Directory stagingRoot;
    late Directory documentsDirectory;
    late File compensationJournal;
    late File originalJournal;
    late File liveDatabase;
    late Directory liveReceipts;

    setUp(() async {
      temporaryRoot = await Directory.systemTemp.createTemp(
        'compensation-recovery-review-',
      );
      stagingRoot = Directory('${temporaryRoot.path}/staging');
      documentsDirectory = Directory('${temporaryRoot.path}/documents');
      await stagingRoot.create();
      await documentsDirectory.create();
      compensationJournal = File(
        '${stagingRoot.path}/restore_compensation_profile-1_token-1.json',
      );
      originalJournal = File(
        '${stagingRoot.path}/restore_commit_profile-1.json',
      );
      liveDatabase = File('${temporaryRoot.path}/profile.db');
      liveReceipts = Directory(
        '${documentsDirectory.path}/private_receipts/profile-1',
      );
      await originalJournal.writeAsString('{}');
      await liveDatabase.writeAsString('encrypted-db-placeholder');
      await liveReceipts.create(recursive: true);
      await compensationJournal.writeAsString(
          jsonEncode({
            'v': 1,
            'profile_id': 'profile-1',
            'status': 'compensation_in_progress',
            'original_journal_path': originalJournal.path,
            'preserved_current_database_path': null,
            'preserved_current_receipts_path': null,
            'planned_compensations': <String>[
              'restore_previous_receipt_directory',
            ],
          }),
          flush: true);
    });

    tearDown(() async {
      if (await temporaryRoot.exists()) {
        await temporaryRoot.delete(recursive: true);
      }
    });

    RecoveryMarkerItem candidate() => RecoveryMarkerItem(
          profileId: const ProfileId('profile-1'),
          status: RecoveryMarkerStatus.compensationNeedsManualReview,
          markerPath: compensationJournal.path,
          originalJournalPath: originalJournal.path,
          preservedCurrentDatabasePath: null,
          preservedCurrentReceiptsPath: null,
          verifiedAttachmentCount: null,
          verifiedTableCounts: const {},
          explanation: 'manual review',
        );

    test('reports current artifact states without authorizing mutation',
        () async {
      final planner = RestoreCompensationRecoveryReviewPlanner(
        databasePathResolver: (_) async => liveDatabase.path,
      );
      final review = await planner.inspect(
        item: candidate(),
        stagingRoot: stagingRoot,
        documentsDirectory: documentsDirectory,
      );

      expect(review.originalJournalState, CompensationArtifactState.present);
      expect(review.liveDatabaseState, CompensationArtifactState.present);
      expect(
        review.liveReceiptDirectoryState,
        CompensationArtifactState.present,
      );
      expect(
          review.plannedCompensations, ['restore_previous_receipt_directory']);
      expect(review.requiresFreshCryptographicAuthentication, isTrue);
      expect(review.canMutate, isFalse);
      expect(review.canUnlockProfile, isFalse);
    });

    test('reports missing live database without treating it as verified',
        () async {
      await liveDatabase.delete();
      final planner = RestoreCompensationRecoveryReviewPlanner(
        databasePathResolver: (_) async => liveDatabase.path,
      );
      final review = await planner.inspect(
        item: candidate(),
        stagingRoot: stagingRoot,
        documentsDirectory: documentsDirectory,
      );

      expect(review.liveDatabaseState, CompensationArtifactState.missing);
      expect(review.canUnlockProfile, isFalse);
    });

    test('rejects original journal path outside staging root', () async {
      await compensationJournal.writeAsString(
          jsonEncode({
            'v': 1,
            'profile_id': 'profile-1',
            'status': 'compensation_in_progress',
            'original_journal_path': '${temporaryRoot.path}/outside.json',
            'preserved_current_database_path': null,
            'preserved_current_receipts_path': null,
            'planned_compensations': <String>[
              'restore_previous_receipt_directory',
            ],
          }),
          flush: true);
      final planner = RestoreCompensationRecoveryReviewPlanner(
        databasePathResolver: (_) async => liveDatabase.path,
      );
      await expectLater(
        planner.inspect(
          item: candidate(),
          stagingRoot: stagingRoot,
          documentsDirectory: documentsDirectory,
        ),
        throwsFormatException,
      );
    });

    test('rejects candidate with a different marker status', () async {
      final planner = RestoreCompensationRecoveryReviewPlanner(
        databasePathResolver: (_) async => liveDatabase.path,
      );
      final invalid = RecoveryMarkerItem(
        profileId: const ProfileId('profile-1'),
        status: RecoveryMarkerStatus.markerInvalid,
        markerPath: compensationJournal.path,
        originalJournalPath: null,
        preservedCurrentDatabasePath: null,
        preservedCurrentReceiptsPath: null,
        verifiedAttachmentCount: null,
        verifiedTableCounts: const {},
        explanation: 'invalid',
      );
      await expectLater(
        planner.inspect(
          item: invalid,
          stagingRoot: stagingRoot,
          documentsDirectory: documentsDirectory,
        ),
        throwsStateError,
      );
    });
  });
}
