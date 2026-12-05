import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_recovery_marker_reconciler.dart';

void main() {
  late Directory root;
  late Directory documents;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mmm-marker-conflict-');
    documents = Directory('${root.path}/documents');
    await documents.create(recursive: true);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('flags pending marker when durable counterpart also exists', () async {
    final durable = File(
      '${root.path}/restore_recovery_profile-abc_token.json',
    );
    final pending = File('${durable.path}.pending');
    await durable.writeAsString('{"status":"rollback_applied_verified"}');
    await pending.writeAsString('{"status":"cleanup_completed"}');

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );
    final pendingItem = items.singleWhere(
      (item) =>
          item.status == RecoveryMarkerStatus.pendingMarkerNeedsManualReview,
    );

    expect(pendingItem.durableCounterpartExists, isTrue);
    expect(await durable.exists(), isTrue);
    expect(await pending.exists(), isTrue);
  });

  test('reports no durable counterpart when only pending file exists',
      () async {
    final pending = File(
      '${root.path}/restore_recovery_profile-abc_token.json.pending',
    );
    await pending.writeAsString('{}');

    final items = await RestoreRecoveryMarkerReconciler().inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items.single.durableCounterpartExists, isFalse);
  });
}
