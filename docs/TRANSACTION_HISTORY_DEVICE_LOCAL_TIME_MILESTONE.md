# Transaction History Device-Local Time Consistency Milestone

## Code changes
- Transaction history filtering, list rows, details, and edit initialization now parse stored timestamps through `TransactionTimestamp.parseForDeviceDisplay`.
- List and detail date/time labels now use Flutter locale-aware date and time formatting, including the device 12/24-hour preference.
- Editing a transaction date uses `combineLocalDateAndClock` to preserve the existing clock components and detect nonexistent local times on the newly selected date.
- Edited transactions serialize through the shared `TransactionTimestamp.toUtcIso8601` helper, matching transaction creation and the UTC preview.
- Date filter labels now use locale-aware date formatting.

## Why it matters
The earlier transaction creation flow used shared UTC/local-time helpers, but transaction history and editing had separate timestamp parsing/serialization paths. This milestone aligns those paths and prevents edit operations from silently changing timestamp handling.

## Validation status
- Source-level replacements and the shared helper call sites were checked.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
