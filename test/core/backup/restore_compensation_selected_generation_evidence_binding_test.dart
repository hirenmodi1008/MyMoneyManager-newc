import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('selected generation evidence binding source contract', () {
    late String binder;
    late String verifier;

    setUpAll(() async {
      binder = await File(
        'lib/core/backup/restore_compensation_selected_generation_evidence_binding.dart',
      ).readAsString();
      verifier = await File(
        'lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart',
      ).readAsString();
    });

    test('binds plan, integrity evidence, staged files and journal identity',
        () {
      for (final token in [
        'transactionPlanSha256',
        'finalIntegrityEvidenceDigest',
        'stagedDatabaseSha256',
        'stagedReceiptArchiveSha256',
        'latestJournalDigest',
        'nextJournalIntentDigest',
        'bindingDigest',
        'explicitChoice',
      ]) {
        expect(binder, contains(token));
      }
    });

    test('requires all integrity evidence and exact five-snapshot journal', () {
      for (final token in [
        'SelectedGenerationIntegrityStatus.verified',
        'canonicalPathsResolved',
        'selectedSourceDatabaseVerified',
        'selectedSourceReceiptsVerified',
        'stagedDatabaseVerified',
        'stagedReceiptArchiveVerified',
        'stagedArtifactsIsolated',
        'snapshots.length != 5',
        'installSelectedReceipts',
      ]) {
        expect(binder, contains(token));
      }
    });

    test('prepares but does not persist the next write-ahead intent', () {
      expect(binder, contains('latest.begin('));
      expect(binder, contains('canAppendJournal => false'));
      expect(binder, contains('canInstallSelectedGeneration => false'));
      expect(binder, isNot(contains('saveDurably(')));
      expect(binder, isNot(contains('createExclusive(')));
      expect(binder, isNot(contains('.rename(')));
      expect(binder, isNot(contains('.delete(')));
    });

    test('uses the same NUL-delimited UTF-8 receipt manifest convention', () {
      expect(verifier, contains('utf8.encode('));
      expect(verifier, contains(r'\u0000'));
      expect(verifier, contains(r'\n'));
    });
  });
}
