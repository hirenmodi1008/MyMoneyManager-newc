# Milestone 139: Ledger multiple payment and receipt history

## Included
- Settlement entry form now offers a payment/receipt date.
- Selected date is passed to the existing atomic settlement operation.
- Settlement account choices exclude archived accounts and retain currency matching.
- Multiple partial settlements remain supported by the existing repository.
- Existing overpayment protection remains enforced in the repository.
- Individual history events are ordered newest first.
- Each ledger entry shows the count of payment/receipt events and their total.
- Each event retains its own amount, date, account and note.

## Data integrity
- Existing `settle()` repository operation remains transactional.
- A settlement continues to create the linked finance transaction and ledger history event atomically.
- A settlement cannot exceed the remaining outstanding amount.
- No settlement history rows are merged or overwritten by this milestone.
- This milestone does not add editing or deletion of historical payments.

## Database-level validation
- Added SQLite integration tests that execute the actual production SQL extracted from `partyOpeningBalances()`.
- Tests cover entries minus settlements, date cutoff behavior, later settlements, and separation by currency and receivable/payable direction.
- These SQLite tests validate the SQL query, not Flutter widget execution or the sqflite_sqlcipher plugin runtime.

## Remaining validation
Flutter/Dart SDK is unavailable in this environment. Dart analyzer, Flutter tests, APK build, and Android/iOS device testing remain pending.
