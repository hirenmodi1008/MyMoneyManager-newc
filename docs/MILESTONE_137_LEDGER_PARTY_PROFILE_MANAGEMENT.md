# Milestone 137: Ledger party profile management

## Included
- Edit an active person's or company's name, type, phone number, and note.
- Validate non-empty names and supported party types before updating.
- Archive action requires explicit confirmation.
- Archiving is blocked while any ledger entry for the party has a positive outstanding balance.
- Archiving updates only the party's archive status. It does not delete ledger entries, settlement history, or linked finance transactions.
- Archived parties can be listed from the ledger screen and restored.
- New ledger entries continue to use active parties only.

## Data safety
- Archive is a reversible visibility/status change, not deletion.
- Fully settled historical entries remain stored and linked.
- Existing settlement records and money transactions are not rewritten.
- The archive check sums outstanding amounts across all entries for the party, not only the currently displayed currency summary.
- All repository operations retain the active profile ownership check.

## Validation
Source-contract tests cover update validation, archive blocking, preservation of history, and restore support. Flutter/Dart SDK is unavailable here, so Dart analyzer, Flutter tests, APK build, and device interaction tests remain pending.
