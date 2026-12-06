import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_recovery_marker_reconciler.dart';

void main() {
  late Directory root;
  late Directory documents;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mmm-marker-test-');
    documents = Directory('${root.path}/documents');
    await documents.create(recursive: true);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<File> writeMarker({
    required String status,
    bool deletedDb = true,
    bool deletedReceipts = true,
    bool deletedJournal = true,
    bool createJournal = false,
  }) async {
    const profile = 'profile-abc';
    final journal = File('${root.path}/restore_commit_$profile.json');
    if (createJournal) await journal.writeAsString('{}');
    final currentDb = File('${root.path}/recovery_current_$profile.db');
    await currentDb.writeAsBytes([1, 2, 3]);
    final liveReceipts = Directory(
      '${documents.path}/private_receipts/$profile.recovery-token.displaced',
    );
    await liveReceipts.create(recursive: true);
    final marker = File('${root.path}/restore_recovery_${profile}_token.json');
    await marker.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': profile,
      'status': status,
      'original_journal_path': journal.path,
      'preserved_current_database_path': currentDb.path,
      'preserved_current_receipts_path': liveReceipts.path,
      'verified_attachment_count': 0,
      'verified_table_counts': {'accounts': 1},
      if (status == 'cleanup_completed') ...{
        'deleted_previous_database': deletedDb,
        'deleted_previous_receipts': deletedReceipts,
        'deleted_original_journal': deletedJournal,
        'cleanup_completed_utc': DateTime.utc(2026, 1, 1).toIso8601String(),
      },
    }));
    return marker;
  }

  test('refuses a symlink as the staging root', () async {
    final realDirectory = Directory('${root.path}/real_staging');
    await realDirectory.create();
    final marker =
        File('${realDirectory.path}/restore_recovery_profile-abc_token.json');
    await marker.writeAsString('{}');
    final linkedRoot = Directory('${root.path}/linked_staging');
    try {
      await Link(linkedRoot.path).create(realDirectory.path);
    } on FileSystemException {
      return;
    }

    await expectLater(
      RestoreRecoveryMarkerReconciler().inspect(
        stagingRoot: linkedRoot,
        documentsDirectory: documents,
      ),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('returns no markers when the staging root does not exist', () async {
    final missingRoot = Directory('${root.path}/missing_staging');
    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: missingRoot,
      documentsDirectory: documents,
    );
    expect(items, isEmpty);
  });

  test(
      'recognizes cleanup completed only with all deletion flags and no journal',
      () async {
    await writeMarker(status: 'cleanup_completed');
    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );
    expect(items, hasLength(1));
    expect(items.single.status, RecoveryMarkerStatus.cleanupCompleted);
  });

  test('rejects cleanup marker with an incomplete deletion record', () async {
    await writeMarker(status: 'cleanup_completed', deletedReceipts: false);
    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );
    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test('rejects cleanup marker while original journal still exists', () async {
    await writeMarker(status: 'cleanup_completed', createJournal: true);
    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );
    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test('keeps awaiting-cleanup marker separate from completed status',
      () async {
    await writeMarker(
      status: 'rollback_applied_verified',
      createJournal: true,
    );
    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );
    expect(items.single.status,
        RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup);
  });
  test('rejects durable marker larger than 64 KiB', () async {
    const profile = 'profile-abc';
    final marker = File(
      '${root.path}/restore_recovery_${profile}_oversized.json',
    );
    await marker.writeAsString(
      '{"v":1,"profile_id":"$profile","status":"cleanup_completed","padding":"'
      '${List<String>.filled(64 * 1024, 'x').join()}"}',
    );

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
    expect(items.single.originalJournalPath, isNull);
    expect(items.single.explanation, contains('64 KiB'));
  });

  test('rejects invalid UTF-8 in durable marker', () async {
    final marker = File(
      '${root.path}/restore_recovery_profile-abc_invalid.json',
    );
    await marker.writeAsBytes([0xff, 0xfe]);

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
    expect(items.single.originalJournalPath, isNull);
  });

  test('rejects unsafe embedded profile ID in durable marker', () async {
    final marker = File('${root.path}/restore_recovery_.._token.json');
    await marker.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': '..',
      'status': 'rollback_applied_verified',
      'original_journal_path': '${root.path}/restore_commit_...json',
      'verified_attachment_count': 0,
      'verified_table_counts': <String, int>{},
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
    expect(items.single.profileId.value, 'unknown');
    expect(items.single.originalJournalPath, isNull);
    expect(items.single.explanation,
        contains('Recovery marker is invalid or untrusted'));
  });

  test('rejects durable marker with malformed recovery token', () async {
    const profile = 'profile-abc';
    final marker = File(
      '${root.path}/restore_recovery_${profile}_bad.token.json',
    );
    await marker.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': profile,
      'status': 'rollback_applied_verified',
      'original_journal_path': '${root.path}/restore_commit_$profile.json',
      'verified_attachment_count': 0,
      'verified_table_counts': <String, int>{},
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
    expect(items.single.originalJournalPath, isNull);
    expect(items.single.explanation,
        contains('Recovery marker is invalid or untrusted'));
  });

  test('rejects durable marker with empty recovery token', () async {
    const profile = 'profile-abc';
    final marker = File('${root.path}/restore_recovery_${profile}_.json');
    await marker.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': profile,
      'status': 'rollback_applied_verified',
      'original_journal_path': '${root.path}/restore_commit_$profile.json',
      'verified_attachment_count': 0,
      'verified_table_counts': <String, int>{},
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
    expect(items.single.originalJournalPath, isNull);
  });

  test('rejects durable marker with unknown schema fields', () async {
    final marker = await writeMarker(status: 'rollback_applied_verified');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['unexpected_path'] = '${root.path}/do-not-trust';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
    expect(items.single.originalJournalPath, isNull);
    expect(items.single.explanation, contains('schema'));
  });

  test('rejects negative verified attachment count', () async {
    final marker = await writeMarker(status: 'rollback_applied_verified');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['verified_attachment_count'] = -1;
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test('rejects cleanup flags on an awaiting-cleanup marker', () async {
    final marker = await writeMarker(status: 'rollback_applied_verified');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['deleted_previous_database'] = true;
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test('rejects unsafe verified table-count keys', () async {
    final marker = await writeMarker(status: 'rollback_applied_verified');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['verified_table_counts'] = {'../accounts': 1};
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test(
      'rejects relative journal paths instead of resolving them against process cwd',
      () async {
    final marker = await writeMarker(status: 'rollback_applied_verified');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['original_journal_path'] = 'restore_commit_profile-abc.json';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
    expect(items.single.originalJournalPath, isNull);
  });

  test('rejects relative preserved database paths', () async {
    final marker = await writeMarker(status: 'rollback_applied_verified');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['preserved_current_database_path'] = 'recovery_current_profile-abc.db';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
    expect(items.single.originalJournalPath, isNull);
  });

  test('rejects non-boolean cleanup deletion flags', () async {
    final marker = await writeMarker(status: 'cleanup_completed');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['deleted_previous_database'] = 'true';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
    expect(items.single.originalJournalPath, isNull);
  });

  test('rejects invalid cleanup completion timestamp', () async {
    final marker = await writeMarker(status: 'cleanup_completed');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['cleanup_completed_utc'] = 'not-a-timestamp';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
    expect(items.single.originalJournalPath, isNull);
  });

  test('rejects cleanup timestamp without seconds precision', () async {
    final marker = await writeMarker(status: 'cleanup_completed');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['cleanup_completed_utc'] = '2026-01-01T00:00Z';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test('rejects calendar-overflow cleanup timestamp', () async {
    final marker = await writeMarker(status: 'cleanup_completed');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['cleanup_completed_utc'] = '2026-02-30T12:00:00Z';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test('rejects out-of-range UTC timestamp components', () async {
    const invalidTimestamps = <String>[
      '2023-02-29T12:00:00Z',
      '2026-13-01T12:00:00Z',
      '2026-01-00T12:00:00Z',
      '2026-01-01T24:00:00Z',
      '2026-01-01T12:60:00Z',
      '2026-01-01T12:00:60Z',
      '2026-01-01T12:00:00.1234567Z',
    ];

    for (final timestamp in invalidTimestamps) {
      final marker = await writeMarker(status: 'cleanup_completed');
      final data =
          jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
      data['cleanup_completed_utc'] = timestamp;
      await marker.writeAsString(jsonEncode(data));

      final items = await RestoreRecoveryMarkerReconciler().inspect(
        stagingRoot: root,
        documentsDirectory: documents,
      );

      expect(
        items.single.status,
        RecoveryMarkerStatus.markerInvalid,
        reason: 'Timestamp should be rejected: $timestamp',
      );
    }
  });

  test('rejects year zero in cleanup timestamp', () async {
    final marker = await writeMarker(status: 'cleanup_completed');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['cleanup_completed_utc'] = '0000-01-01T00:00:00Z';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test('accepts valid early four-digit Gregorian years', () async {
    const validTimestamps = <String>[
      '0001-01-01T00:00:00Z',
      '0099-12-31T23:59:59Z',
      '0004-02-29T12:00:00Z',
      '0400-02-29T12:00:00Z',
    ];

    for (final timestamp in validTimestamps) {
      final marker = await writeMarker(status: 'cleanup_completed');
      final data =
          jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
      data['cleanup_completed_utc'] = timestamp;
      await marker.writeAsString(jsonEncode(data));

      final items = await RestoreRecoveryMarkerReconciler().inspect(
        stagingRoot: root,
        documentsDirectory: documents,
      );

      expect(
        items.single.status,
        RecoveryMarkerStatus.cleanupCompleted,
        reason: 'Timestamp should be accepted: $timestamp',
      );
    }
  });

  test('rejects century years that are not Gregorian leap years', () async {
    final marker = await writeMarker(status: 'cleanup_completed');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['cleanup_completed_utc'] = '0100-02-29T12:00:00Z';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test('accepts a valid leap-day cleanup timestamp', () async {
    final marker = await writeMarker(status: 'cleanup_completed');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['cleanup_completed_utc'] = '2024-02-29T12:00:00.123456Z';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.cleanupCompleted);
  });

  test('accepts every supported fractional-second precision', () async {
    const timestamps = <String>[
      '2026-01-01T00:00:00Z',
      '2026-01-01T00:00:00.1Z',
      '2026-01-01T00:00:00.12Z',
      '2026-01-01T00:00:00.123Z',
      '2026-01-01T00:00:00.1234Z',
      '2026-01-01T00:00:00.12345Z',
      '2026-01-01T00:00:00.123456Z',
    ];

    for (final timestamp in timestamps) {
      final marker = await writeMarker(status: 'cleanup_completed');
      final data =
          jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
      data['cleanup_completed_utc'] = timestamp;
      await marker.writeAsString(jsonEncode(data));

      final items = await RestoreRecoveryMarkerReconciler().inspect(
        stagingRoot: root,
        documentsDirectory: documents,
      );

      expect(
        items.single.status,
        RecoveryMarkerStatus.cleanupCompleted,
        reason: 'Timestamp should be accepted: $timestamp',
      );
      await marker.delete();
    }
  });

  test('rejects cleanup completion timestamp without explicit UTC suffix',
      () async {
    final marker = await writeMarker(status: 'cleanup_completed');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data['cleanup_completed_utc'] = '2026-01-01T00:00:00+05:30';
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test('rejects cleanup marker missing its completion timestamp', () async {
    final marker = await writeMarker(status: 'cleanup_completed');
    final data =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    data.remove('cleanup_completed_utc');
    await marker.writeAsString(jsonEncode(data));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.markerInvalid);
  });

  test('does not follow symlink for preserved database artifact', () async {
    final marker = await writeMarker(
      status: 'rollback_applied_verified',
      createJournal: true,
    );
    final currentDb = File('${root.path}/recovery_current_profile-abc.db');
    await currentDb.delete();
    final target = File('${root.path}/unrelated.db');
    await target.writeAsBytes([1, 2, 3]);
    try {
      await Link(currentDb.path).create(target.path);
    } on FileSystemException {
      // Some platforms or test environments do not permit symlink creation.
      return;
    }

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(await marker.exists(), isTrue);
    expect(items.single.status, RecoveryMarkerStatus.artifactsChanged);
  });

  test('does not follow symlink for original restore journal', () async {
    await writeMarker(
      status: 'rollback_applied_verified',
      createJournal: true,
    );
    final journal = File('${root.path}/restore_commit_profile-abc.json');
    await journal.delete();
    final target = File('${root.path}/unrelated_journal.json');
    await target.writeAsString('{}');
    try {
      await Link(journal.path).create(target.path);
    } on FileSystemException {
      return;
    }

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.artifactsChanged);
  });

  test('does not follow symlink for preserved receipt directory', () async {
    await writeMarker(
      status: 'rollback_applied_verified',
      createJournal: true,
    );
    final receipts = Directory(
      '${documents.path}/private_receipts/profile-abc.recovery-token.displaced',
    );
    await receipts.delete(recursive: true);
    final target = Directory('${root.path}/unrelated_receipts');
    await target.create();
    try {
      await Link(receipts.path).create(target.path);
    } on FileSystemException {
      return;
    }

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status, RecoveryMarkerStatus.artifactsChanged);
  });
}
