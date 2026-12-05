# Transaction Locale-Aware Date Display Milestone

## Code change
- Transaction entry date subtitle now uses Flutter `MaterialLocalizations.formatMediumDate`.
- The displayed date therefore follows the active app locale instead of forcing a hard-coded `DD/MM/YYYY` layout.
- Date selection and stored UTC timestamp behavior are unchanged.

## Validation status
- Source change was checked for the expected replacement.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
