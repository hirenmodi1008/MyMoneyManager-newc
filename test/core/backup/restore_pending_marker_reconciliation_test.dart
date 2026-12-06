import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_recovery_marker_reconciler.dart';

void main() {
  late Directory root;
  late Directory documents;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mmm-pending-marker-');
    documents = Directory('${root.path}/documents');
    await documents.create(recursive: true);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('surfaces pending marker as manual review and does not promote it',
      () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsString('{"status":"cleanup_completed"}');

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items, hasLength(1));
    expect(
      items.single.status,
      RecoveryMarkerStatus.pendingMarkerNeedsManualReview,
    );
    expect(items.single.profileId.value, 'unknown');
    expect(await pending.exists(), isTrue);
  });

  test('ignores unrelated pending files', () async {
    await File('${root.path}/other.json.pending').writeAsString('{}');

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items, isEmpty);
  });
}
