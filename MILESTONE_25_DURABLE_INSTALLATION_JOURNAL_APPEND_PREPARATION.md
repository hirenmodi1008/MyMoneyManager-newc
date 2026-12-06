# Milestone 25: Durable Installation Journal Append Preparation

## Added
- `restore_compensation_selected_generation_journal_append_preparation.dart`
- Reads the native durable journal again through `NativeDurableCompensationTransactionJournalStore.readSnapshots()`.
- Requires the same transaction filename, profile, marker, explicit generation choice, five-snapshot history, and completed preservation boundary.
- Recomputes the evidence-binding digest and rechecks the exact latest native snapshot digest.
- Computes the first `installSelectedReceipts` write-ahead in-flight snapshot and returns the expected previous snapshot plus proposed append payload and SHA-256 values.
- The preparation result records the exact expected prior snapshot and proposed in-flight snapshot. It is evidence data, not an authorization token.

## Explicitly not implemented
- The proposed journal snapshot is NOT appended or persisted.
- No `saveDurably`, `createExclusive`, transaction runner, or filesystem mutation is called.
- No canonical receipt/database installation, rollback, profile unlock, or artifact cleanup.
- No automatic crash recovery.

## Validation
- Python source-contract checks: 10/10 passed.
- ZIP archive integrity and inclusion checks are performed when packaging.
- Flutter and Dart executables are unavailable in this environment. Dart tests, formatting, analyzer, Android/iOS builds, and device power-loss tests remain unverified.
