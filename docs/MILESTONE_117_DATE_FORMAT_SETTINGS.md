# Milestone 117 and 118: Custom date format setting

## Delivered
- Device-level date display preference backed by Flutter Secure Storage.
- Supported formats: `DD/MM/YYYY`, `MM/DD/YYYY`, and `YYYY-MM-DD`.
- Settings screen with dropdown and live preview.
- Preference is saved immediately and independently of the active finance profile.
- Fallback to `DD/MM/YYYY` if no valid setting is saved.
- Applied to dashboard recent transactions, ledger statement PDF, report budget periods, transaction history (including date filters and details), transaction entry selected date, recurring due-date labels, and notification diagnostics history.

## Data behavior
- Stored transaction timestamps and database values are unchanged.
- This is strictly a presentation preference. Date picker's native calendar header remains controlled by the device locale; selected-date labels use the chosen format.

## Verification
- Focused Python source regression tests: 5 passed.
- Full Python tooling suite: 579 passed.
- Native C++ host tests: 14 passed.
- Flutter and Dart SDK were not available, so Flutter package resolution, formatting, analyzer, Flutter tests, APK build, and device UI verification were not run.
