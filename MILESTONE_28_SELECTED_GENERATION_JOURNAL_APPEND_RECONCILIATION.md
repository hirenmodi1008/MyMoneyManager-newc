# Milestone 28: Selected Generation Journal Append Reconciliation

## Scope
- Adds a read-only reconciler for interrupted or uncertain installation-intent journal appends.
- Revalidates the profile-bound append authorization digest and its preparation bindings.
- Classifies the exact five-snapshot pre-append journal as `appendNotObserved`.
- Classifies the exact six-snapshot journal ending in the expected `installSelectedReceipts` in-flight record as `appendObservedAndVerified`.
- Classifies mismatched counts, mismatched records, partial/corrupt reads, and unavailable native reads as manual-review outcomes.

## Safety boundary
- Reconciliation only reads the native journal.
- It never retries an append, repairs/truncates a partial journal, advances the transaction, installs receipts/database, replaces canonical files, rolls back, unlocks a profile, or deletes artifacts.
- `appendNotObserved` is a finding, not permission for an automatic retry. A separate fresh authorization and user-confirmed workflow would be required.
- All install, replacement, rollback, unlock, and cleanup capabilities remain false.

## Validation
- Source-contract checks and ZIP integrity checks are run during packaging.
- Dart/Flutter tests, formatting, analyzer, Android/iOS builds, native device execution, and power-loss tests require a Flutter/Dart environment and supported devices. They are not claimed as passed unless actually run.
