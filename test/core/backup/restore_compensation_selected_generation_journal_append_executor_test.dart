import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_generation_journal_append_executor.dart';

void main() {
  test('verified append result never grants follow-on filesystem capabilities',
      () {
    const result = SelectedGenerationJournalAppendResult(
      status: SelectedGenerationJournalAppendStatus.appendedAndReadBackVerified,
      snapshotCount: 6,
      detailCode: 'APPEND_READBACK_VERIFIED',
    );

    expect(result.appendAttempted, isTrue);
    expect(result.appendAndReadBackVerified, isTrue);
    expect(result.canInstallSelectedGeneration, isFalse);
    expect(result.canReplaceCanonicalFiles, isFalse);
    expect(result.canRollback, isFalse);
    expect(result.canUnlockProfile, isFalse);
    expect(result.canDeleteArtifacts, isFalse);
  });

  test('uncertain append result is not reported as verified', () {
    const result = SelectedGenerationJournalAppendResult(
      status: SelectedGenerationJournalAppendStatus.appendOutcomeUncertain,
      snapshotCount: null,
      detailCode: 'NATIVE_APPEND_RESULT_UNCERTAIN',
    );

    expect(result.appendAndReadBackVerified, isFalse);
    expect(result.snapshotCount, isNull);
    expect(result.canInstallSelectedGeneration, isFalse);
  });
}
