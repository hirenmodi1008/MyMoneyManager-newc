# Transaction History Edit UTC Preview Milestone

## Code changes
- Added a live UTC timestamp preview to the Edit Transaction dialog.
- The preview is derived from the dialog's currently selected local date/time using `TransactionTimestamp.toUtcIso8601`.
- Changing either date or time refreshes the preview through the existing `StatefulBuilder` update path.
- The preview is selectable so the exact ISO-8601 value can be copied using the platform selection menu.
- Saving continues to use the same UTC conversion helper.

## Validation status
- Confirmed the preview is inside the edit dialog and derives from the editable `date` state.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
