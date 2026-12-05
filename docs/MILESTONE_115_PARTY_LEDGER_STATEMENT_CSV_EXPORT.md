# Milestone 115: Party Ledger Statement CSV Export

## User-facing changes
- Added an Export CSV action to the party statement dialog.
- Export uses the currently loaded statement rows, including the selected date range.
- Export includes party name, local date, activity type, receivable/payable direction, currency, exact minor-unit amount, decimal amount, account name, and note.
- The save dialog proposes a party-specific filename and date-range suffix.
- Export is UTF-8 with BOM for spreadsheet compatibility and uses CRLF row endings.
- User-controlled text cells are quoted, embedded quotes are doubled, and formula-leading text is prefixed to reduce spreadsheet formula injection risk.
- Empty statements cannot be exported. Cancelling the file picker does not report a successful save.

## Format note
This milestone provides CSV export, not PDF. A PDF implementation needs a verified font embedding strategy for Gujarati and other Unicode party names. A Latin-only PDF fallback would risk corrupting user-visible names, so it was not introduced without a tested multilingual font path. Direct in-app sharing is also not claimed; this implementation saves through the platform file picker.

## Validation
- CSV export source tests: 5 passed.
- Full Python tooling suite: 569 passed.
- Native C++ host tests: 14 passed.
- Flutter and Dart SDKs were unavailable, so Dart formatting, analyzer, Flutter tests, APK build, and device testing were not run.

## Scope
No database schema changes. Existing statement query and settlement accounting are unchanged.
