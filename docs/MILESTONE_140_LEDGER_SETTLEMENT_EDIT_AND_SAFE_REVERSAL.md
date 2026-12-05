# Milestone 140: Ledger settlement editing and safe reversal

## Included
- Schema version 13 adds `is_reversed`, `reversed_at`, and `reversal_note` to ledger settlements.
- Existing profiles migrate with additive columns and default `is_reversed = 0`.
- Active settlements can be edited for amount, date, note, and compatible active account.
- Edit updates the linked finance transaction, ledger settlement, and entry settled total in one database transaction.
- Edits are rejected if the linked finance transaction is missing or the new amount would over-settle the entry.
- Active settlements can be reversed. The original transaction and settlement row are retained.
- Reversal creates a compensating opposite-kind transaction in the same account, marks the original settlement reversed, and decreases the ledger entry's settled total atomically.
- Reversal reason and timestamp are retained.
- Reversed settlements remain visible in history, are marked REVERSED, and cannot be edited or reversed again.
- Reversed settlements are excluded from party statements and opening balance calculations.

## Safety
- No historical finance transaction is hard-deleted.
- No historical settlement row is hard-deleted.
- Missing linked transactions block edit/reversal rather than silently changing only one side.
- Currency and active-account checks remain in force.
- Database transactions protect the multi-row changes.

## Validation limitation
Source-contract tests cover the intended transaction boundaries and guards. Flutter/Dart SDK is not installed in this environment, so Dart analyzer, Flutter tests, APK build and runtime database integration tests could not be executed here.
