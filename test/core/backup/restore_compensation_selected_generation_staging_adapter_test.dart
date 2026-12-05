import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_generation_staging_adapter.dart';

void main() {
  group('selected generation staging adapter source contract', () {
    late String source;

    setUpAll(() async {
      source = await File(
        'lib/core/backup/restore_compensation_selected_generation_staging_adapter.dart',
      ).readAsString();
    });

    test('requires durable native private staging capability', () {
      expect(source, contains('nativeBridgeAvailable'));
      expect(source, contains('durableFileSync'));
      expect(source, contains('durableDirectorySync'));
      expect(source, contains('getStagingDirectoryPath'));
    });

    test('stages both authenticated artifacts with exact fingerprints', () {
      expect(source, contains('plan.sourceFingerprint.databaseSha256'));
      expect(source, contains('plan.sourceFingerprint.databaseLength'));
      expect(source, contains('receiptArchiveSha256'));
      expect(source, contains('receiptArchiveLength'));
      expect(source, contains('VerifiedFileStagingAdapter'));
      expect(source, contains('syncStagedFile'));
    });

    test('does not expose canonical mutation, rollback, unlock or cleanup', () {
      expect(source, contains('canPromoteToCanonicalProfilePaths => false'));
      expect(source, contains('canReplaceCanonicalFiles => false'));
      expect(source, contains('canRollback => false'));
      expect(source, contains('canUnlockProfile => false'));
      expect(source, contains('canDeleteStagedArtifacts => false'));
      expect(source, isNot(contains('promoteStagedFileNoReplace(')));
    });
  });
}
