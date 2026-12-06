import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_restore_crash_recovery.dart';
import 'package:my_money_manager/core/backup/restore_recovery_preflight_guard.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

class _Lookup implements RestorePendingJournalLookup {
  _Lookup(this.items);
  final List<RestoreRecoveryItem> items;
  bool called = false;

  @override
  Future<List<RestoreRecoveryItem>> inspect({
    required Directory stagingRoot,
    required Directory documentsDirectory,
  }) async {
    called = true;
    return items;
  }
}

RestoreRecoveryItem _item({
  RestoreRecoveryStatus status =
      RestoreRecoveryStatus.journalNeedsManualRecovery,
}) =>
    RestoreRecoveryItem(
      profileId: const ProfileId('pending-profile'),
      status: status,
      phase: 'database_installed',
      journalPath: '/tmp/restore_commit_pending-profile.json',
      databaseRollbackExists: true,
      receiptRollbackExists: true,
      liveReceiptDirectoryExists: true,
      databaseExists: true,
      rollbackDatabasePath: '/tmp/previous_profile_pending-profile.db',
      rollbackReceiptsPath: '/docs/private_receipts/pending-profile.rollback',
      hadDatabase: true,
      explanation: 'Interrupted restore',
    );

void main() {
  test('allows restore when no pending journal exists', () async {
    final lookup = _Lookup(const []);
    final guard = RestoreRecoveryPreflightGuard(lookup);

    await guard.ensureNoPendingRecovery(
      stagingRoot: Directory.systemTemp,
      documentsDirectory: Directory.systemTemp,
    );

    expect(lookup.called, isTrue);
  });

  test('blocks restore when a journal needs manual recovery', () async {
    final guard = RestoreRecoveryPreflightGuard(_Lookup([_item()]));

    await expectLater(
      guard.ensureNoPendingRecovery(
        stagingRoot: Directory.systemTemp,
        documentsDirectory: Directory.systemTemp,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('blocks restore when a journal is invalid', () async {
    final guard = RestoreRecoveryPreflightGuard(_Lookup([
      _item(status: RestoreRecoveryStatus.journalInvalid),
    ]));

    await expectLater(
      guard.ensureNoPendingRecovery(
        stagingRoot: Directory.systemTemp,
        documentsDirectory: Directory.systemTemp,
      ),
      throwsA(isA<StateError>()),
    );
  });
}
