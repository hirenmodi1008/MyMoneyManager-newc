import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_recovery_marker_reconciler.dart';

void main() {
  group('restore rollback compensation journal inspection', () {
    late Directory temporaryRoot;
    late Directory stagingRoot;
    late Directory documentsDirectory;

    setUp(() async {
      temporaryRoot = await Directory.systemTemp.createTemp(
        'restore-compensation-journal-test-',
      );
      stagingRoot = Directory('${temporaryRoot.path}/staging');
      documentsDirectory = Directory('${temporaryRoot.path}/documents');
      await stagingRoot.create();
      await documentsDirectory.create();
    });

    tearDown(() async {
      if (await temporaryRoot.exists()) {
        await temporaryRoot.delete(recursive: true);
      }
    });

    test('interrupted compensation journal requires manual review', () async {
      final originalJournal = File(
        '${stagingRoot.path}/restore_commit_profile-1.json',
      );
      final marker = File(
        '${stagingRoot.path}/restore_compensation_profile-1_token-1.json',
      );
      await marker.writeAsString(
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

      final items = await RestoreRecoveryMarkerReconciler().inspect(
        stagingRoot: stagingRoot,
        documentsDirectory: documentsDirectory,
      );

      expect(items, hasLength(1));
      expect(items.single.profileId.value, 'profile-1');
      expect(
        items.single.status,
        RecoveryMarkerStatus.compensationNeedsManualReview,
      );
      expect(items.single.markerPath, marker.path);
      expect(items.single.explanation, contains('manual recovery review'));
    });

    test('unsafe journal path is reported invalid and not trusted', () async {
      final marker = File(
        '${stagingRoot.path}/restore_compensation_profile-1_token-2.json',
      );
      await marker.writeAsString(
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

      final items = await RestoreRecoveryMarkerReconciler().inspect(
        stagingRoot: stagingRoot,
        documentsDirectory: documentsDirectory,
      );

      expect(items, hasLength(1));
      expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
      expect(items.single.originalJournalPath, isNull);
    });
  });
}
