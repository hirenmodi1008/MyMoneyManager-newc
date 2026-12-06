import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('selected generation journal append preparation source contract', () {
    late String source;

    setUpAll(() async {
      source = await File(
        'lib/core/backup/restore_compensation_selected_generation_journal_append_preparation.dart',
      ).readAsString();
    });

    test('re-reads native journal and checks the exact preservation boundary',
        () {
      expect(source, contains('journalStore.readSnapshots()'));
      expect(
          source, contains('snapshots.length != binding.journalSnapshotCount'));
      expect(source, contains('liveReceiptsPreserved'));
      expect(source, contains('preserveLiveDatabase'));
      expect(source, contains('preserveLiveReceipts'));
    });

    test('recomputes the evidence binding and checks previous snapshot digest',
        () {
      expect(source, contains('bindingCanonical'));
      expect(source, contains('binding.bindingDigest'));
      expect(source, contains('binding.latestJournalDigest'));
      expect(source, contains('expectedPreviousSnapshotSha256'));
    });

    test('prepares only the first in-flight intent without appending it', () {
      expect(source, contains('latest.begin('));
      expect(source, contains('installSelectedReceipts'));
      expect(source, contains('proposedInFlightSnapshot'));
      expect(source, contains('appendPerformed => false'));
      expect(source, isNot(contains('saveDurably(')));
      expect(source, isNot(contains('createExclusive(')));
      expect(source, isNot(contains('.rename(')));
      expect(source, isNot(contains('.delete(')));
    });

    test('keeps all recovery capabilities disabled', () {
      for (final token in [
        'canInstallSelectedGeneration => false',
        'canReplaceCanonicalFiles => false',
        'canRollback => false',
        'canUnlockProfile => false',
        'canDeleteArtifacts => false',
      ]) {
        expect(source, contains(token));
      }
    });
  });
}
