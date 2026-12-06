# Transaction UTC Preview Selectable Text Milestone

## Code changes
- Changed the stored UTC timestamp preview from ordinary `Text` to Flutter `SelectableText`.
- Users can now long-press/select and copy the exact UTC ISO-8601 preview from the transaction form.
- The preview still uses `TransactionTimestamp.toUtcIso8601(_date)`, the same conversion used when saving the transaction.
- Date/time selection and persistence behavior are unchanged.

## Validation status
- Confirmed the UTC preview is rendered as `SelectableText`.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
