# Milestone 120: Quick Entry Date Selection

## Delivered

- Added an optional transaction-date control to the in-app Quick Entry sheet.
- New entries still default to the device's current local date and time.
- Users can select a past calendar date without leaving the sheet.
- The selected date is combined with the originally captured device-local clock time.
- The resulting local instant is converted to UTC for storage using the existing `TransactionTimestamp` helper.
- Future dates are not selectable in Quick Entry. The date picker permits dates from 1 January 2000 through the current local date.
- Income, expense, and transfer flows use the same date selection behavior.

## Scope and limitations

- This milestone changes only the in-app Quick Entry sheet.
- It does not add a separate time picker.
- It does not change database schema or transaction repository behavior.
- The date label uses the user's configured date pattern, loaded from the existing date-format preference.

## Validation

The source-level tests verify date-picker wiring and use of the existing local-time/UTC conversion helper. Flutter/Dart SDK execution, analyzer, widget tests, APK build, and device verification require a Flutter environment and are not claimed here.
