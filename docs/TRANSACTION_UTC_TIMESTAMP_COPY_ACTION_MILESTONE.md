# Transaction UTC Timestamp Copy Action Milestone

## Code changes
- Added a dedicated copy icon beside the selectable UTC timestamp preview.
- The action copies the current value produced by `TransactionTimestamp.toUtcIso8601(_date)` to the system clipboard.
- Shows a short confirmation snackbar after the clipboard operation completes.
- Added a tooltip for the copy control.
- The displayed preview and persisted timestamp continue to use the same conversion helper.

## Validation status
- Confirmed the copy action reads the current selected transaction timestamp at tap time.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
