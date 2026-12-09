import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recovery review requires authentication and explicit user confirmation',
      () {
    final source = File(
            'lib/features/profiles/presentation/profile_restore_recovery_screen.dart')
        .readAsStringSync();
    expect(source, contains('BackupRestoreCrashRecovery('));
    expect(source, contains('RestoreRecoveryDecisionPlanner()'));
    expect(source, contains('RestoreRecoveryChoice.keepCurrentGeneration'));
    expect(source, contains('RestoreRecoveryChoice.restorePreviousGeneration'));
    expect(
        source,
        contains(
            'Choosing a generation does not restore it or unlock the profile.'));
    expect(
        source,
        contains(
            'Choosing a generation does not restore it or unlock the profile.'));
    expect(source,
        contains('FreshAuthorizedNativeJournalPreparationCoordinator('));
    expect(source, contains('PRESERVE CURRENT DATA'));
    expect(source, contains('await scope.credentials.verify(password)'));
    expect(source, contains('hasDatabaseArtifacts'));
    expect(source, contains('dedicated file-level recovery procedure'));
    expect(source, contains('remainingFileArtifacts'));

  });
  test('profiles screen exposes recovery review navigation', () {
    final source =
        File('lib/features/profiles/presentation/profiles_screen.dart')
            .readAsStringSync();
    expect(source, contains("'/profiles/backup/recovery'"));
    expect(source, contains('Review interrupted restore'));
  });
}
