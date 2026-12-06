import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_generation_journal_append_reconciliation.dart';

void main() {
  test('append-not-observed is not permission to retry automatically', () {
    const result = SelectedGenerationJournalAppendReconciliation(
      status:
          SelectedGenerationJournalAppendReconciliationStatus.appendNotObserved,
      observedSnapshotCount: 5,
      detailCode: 'EXPECTED_APPEND_NOT_PRESENT',
    );

    expect(result.appendNotObserved, isTrue);
    expect(result.appendObservedAndVerified, isFalse);
    expect(result.mayAutomaticallyRetry, isFalse);
    expect(result.canInstallSelectedGeneration, isFalse);
  });

  test('verified append outcome grants no follow-on transaction capability',
      () {
    const result = SelectedGenerationJournalAppendReconciliation(
      status: SelectedGenerationJournalAppendReconciliationStatus
          .appendObservedAndVerified,
      observedSnapshotCount: 6,
      detailCode: 'EXPECTED_APPEND_PRESENT_AND_VERIFIED',
    );

    expect(result.appendObservedAndVerified, isTrue);
    expect(result.requiresManualReview, isFalse);
    expect(result.mayAutomaticallyRetry, isFalse);
    expect(result.canInstallSelectedGeneration, isFalse);
    expect(result.canReplaceCanonicalFiles, isFalse);
    expect(result.canRollback, isFalse);
    expect(result.canUnlockProfile, isFalse);
    expect(result.canDeleteArtifacts, isFalse);
  });

  test('unavailable journal always requires manual review', () {
    const result = SelectedGenerationJournalAppendReconciliation(
      status: SelectedGenerationJournalAppendReconciliationStatus
          .journalUnavailable,
      observedSnapshotCount: null,
      detailCode: 'JOURNAL_READ_OR_PARSE_UNAVAILABLE',
    );

    expect(result.requiresManualReview, isTrue);
    expect(result.mayAutomaticallyRetry, isFalse);
    expect(result.observedSnapshotCount, isNull);
  });
}
