import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('selected generation journal commit gate source contract', () {
    late String source;

    setUpAll(() async {
      source = await File(
        'lib/core/backup/restore_compensation_selected_generation_journal_commit_gate.dart',
      ).readAsString();
    });

    test(
        'requires explicit profile-bound typed confirmation and risk acknowledgement',
        () {
      expect(source, contains('COMMIT INSTALLATION JOURNAL'));
      expect(source, contains('typedConfirmation != expectedPhrase'));
      expect(source, contains('!riskAcknowledged'));
    });

    test('rechecks native journal head and exact next in-flight snapshot', () {
      expect(source, contains('journalStore.readSnapshots()'));
      expect(source, contains('expectedPreviousSnapshotSha256'));
      expect(source, contains('installSelectedReceipts'));
      expect(source, contains('proposedInFlightSnapshotSha256'));
      expect(source, contains('liveReceiptsPreserved'));
    });

    test(
        'rehashes staged database and receipt archive immediately before authorization',
        () {
      expect(source, contains('_verifyStagedFile('));
      expect(source, contains('FileSystemEntity.type'));
      expect(source, contains('file.openRead()'));
      expect(source, contains('expectedSha256'));
      expect(source, contains('expectedLength'));
    });

    test('authorization is limited to journal append and does not mutate files',
        () {
      expect(source, contains('authorizesOnlyJournalAppend => true'));
      expect(source, contains('appendPerformed => false'));
      expect(source, contains('canInstallSelectedGeneration => false'));
      expect(source, contains('canReplaceCanonicalFiles => false'));
      expect(source, contains('canRollback => false'));
      expect(source, contains('canUnlockProfile => false'));
      expect(source, contains('canDeleteArtifacts => false'));
      expect(source, isNot(contains('saveDurably(')));
      expect(source, isNot(contains('createExclusive(')));
      expect(source, isNot(contains('.rename(')));
      expect(source, isNot(contains('.delete(')));
    });
  });
}
