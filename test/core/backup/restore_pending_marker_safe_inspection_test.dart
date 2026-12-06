import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_recovery_marker_reconciler.dart';

void main() {
  late Directory root;
  late Directory documents;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mmm-pending-safe-inspect-');
    documents = Directory('${root.path}/documents');
    await documents.create(recursive: true);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('extracts profile ID from bounded, matching pending marker', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
      'original_journal_path': '/untrusted/path',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'profile-abc');
    expect(
      items.single.status,
      RecoveryMarkerStatus.pendingMarkerNeedsManualReview,
    );
    // The untrusted journal path is deliberately not surfaced.
    expect(items.single.originalJournalPath, isNull);
    expect(items.single.explanation, contains('authenticity'));
  });

  test('does not trust mismatched filename identity', () async {
    final pending = File(
      '${root.path}/restore_recovery_other_token.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );
    expect(items.single.profileId.value, 'unknown');
    expect(items.single.explanation,
        contains('filename or recovery token does not match'));
  });

  test('bounds pending marker file size', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsString(List<String>.filled(64 * 1024 + 1, 'x').join());

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );
    expect(items.single.profileId.value, 'unknown');
    expect(items.single.explanation, contains('64 KiB'));
  });

  test('treats malformed pending JSON as untrusted manual-review data',
      () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsString('{not-json');

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
    expect(items.single.profileId.value, 'unknown');
    expect(items.single.originalJournalPath, isNull);
    expect(items.single.explanation, contains('could not be safely inspected'));
  });

  test('rejects path-like profile IDs in pending marker JSON', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': '../profile-abc',
      'status': 'cleanup_completed',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'unknown');
    expect(items.single.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
    expect(items.single.originalJournalPath, isNull);
    expect(items.single.explanation, contains('unsafe characters'));
  });

  test('rejects empty profile ID in pending marker JSON', () async {
    final pending = File(
      '${root.path}/restore_recovery__token.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': '',
      'status': 'cleanup_completed',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'unknown');
    expect(items.single.explanation, contains('unsafe characters'));
  });

  test('rejects extra fields in pending marker JSON', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
      'original_journal_path': '/untrusted/path',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'unknown');
    expect(items.single.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
    expect(items.single.originalJournalPath, isNull);
    expect(items.single.explanation, contains('JSON shape'));
  });

  test('rejects non-string status in pending marker JSON', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 7,
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'unknown');
    expect(items.single.explanation, contains('JSON shape'));
  });

  test('rejects unsafe or empty recovery token in pending filename', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_!bad.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'unknown');
    expect(items.single.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
    expect(items.single.explanation, contains('recovery token'));
  });

  test('rejects pending filename with no recovery token', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'unknown');
    expect(items.single.explanation, contains('recovery token'));
  });

  test('accepts a well-formed pending filename with a valid token', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token-123.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'profile-abc');
    expect(items.single.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
    expect(items.single.originalJournalPath, isNull);
    expect(items.single.explanation, contains('authenticity'));
  });

  test(
      'matches the embedded profile ID rather than a literal interpolation token',
      () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token-123.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'profile-abc');
    expect(items.single.explanation, contains('authenticity'));
    expect(items.single.originalJournalPath, isNull);
  });

  test('rejects invalid UTF-8 without exposing marker fields', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsBytes([0xff, 0xfe, 0xfd]);

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'unknown');
    expect(items.single.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
    expect(items.single.originalJournalPath, isNull);
    expect(items.single.explanation, contains('could not be safely inspected'));
  });

  test('accepts the maximum 128-character recovery token', () async {
    final token = 'a' * 128;
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_$token.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'profile-abc');
    expect(items.single.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
    expect(items.single.originalJournalPath, isNull);
  });

  test('rejects a 129-character recovery token', () async {
    final token = 'a' * 129;
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_$token.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.profileId.value, 'unknown');
    expect(items.single.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
    expect(items.single.explanation, contains('recovery token'));
  });

  test('does not follow a symlink to a pending marker file', () async {
    final target = File('${root.path}/real_marker.json.pending');
    await target.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));
    final link = Link(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );

    try {
      await link.create(target.path);
    } on FileSystemException {
      markTestSkipped(
          'Symbolic links are not available in this test environment.');
    }

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    // The real target has no recognized marker filename, and the symlink
    // itself is not followed because the directory scan uses followLinks:false.
    expect(items, isEmpty);
  });

  test('does not count a symlink as a durable marker counterpart', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));

    final realTarget = File('${root.path}/unrelated_target.json');
    await realTarget.writeAsString('{}');
    final durableLink = Link(
      '${root.path}/restore_recovery_profile-abc_token.json',
    );
    try {
      await durableLink.create(realTarget.path);
    } on FileSystemException {
      markTestSkipped(
          'Symbolic links are not available in this test environment.');
    }

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
    expect(items.single.durableCounterpartExists, isFalse);
    expect(items.single.explanation,
        contains('without its durable JSON counterpart'));
  });

  test('returns recovery markers in deterministic path order', () async {
    final second = File(
      '${root.path}/restore_recovery_profile-abc_zeta.json.pending',
    );
    final first = File(
      '${root.path}/restore_recovery_profile-abc_alpha.json.pending',
    );

    final marker = {
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    };
    await second.writeAsString(jsonEncode(marker));
    await first.writeAsString(jsonEncode(marker));

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items, hasLength(2));
    expect(
      items.map((item) => item.markerPath).toList(),
      [first.path, second.path],
    );
  });

  test('does not count a directory as a durable marker counterpart', () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));
    final counterpartDirectory = Directory(
      '${root.path}/restore_recovery_profile-abc_token.json',
    );
    await counterpartDirectory.create();

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.durableCounterpartExists, isFalse);
    expect(items.single.durableCounterpartInspectionFailed, isFalse);
    expect(items.single.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
  });

  test('keeps valid marker inspection independent from invalid marker data',
      () async {
    final validPending = File(
      '${root.path}/restore_recovery_profile-abc_valid.json.pending',
    );
    await validPending.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-abc',
      'status': 'cleanup_completed',
    }));

    final malformedDurable = File(
      '${root.path}/restore_recovery_profile-abc_durable.json',
    );
    await malformedDurable.writeAsString('{broken-json');

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items, hasLength(2));
    final pendingItem = items.firstWhere(
      (item) => item.markerPath.endsWith('.json.pending'),
    );
    final durableItem = items.firstWhere(
      (item) => item.markerPath.endsWith('.json'),
    );
    expect(pendingItem.status,
        RecoveryMarkerStatus.pendingMarkerNeedsManualReview);
    expect(durableItem.status, RecoveryMarkerStatus.markerInvalid);
    expect(durableItem.originalJournalPath, isNull);
  });
}
