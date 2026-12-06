import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_restore_integrity_verifier.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  test('rejects invalid key sizes before opening staged database', () async {
    final verifier = BackupRestoreIntegrityVerifier();
    await expectLater(
      verifier.verify(
        stagingDirectory: Directory.systemTemp,
        expectedProfileId: ProfileId('profile-x'),
        databaseKey: [1],
        receiptKey: List<int>.filled(32, 2),
      ),
      throwsArgumentError,
    );
  });
}
