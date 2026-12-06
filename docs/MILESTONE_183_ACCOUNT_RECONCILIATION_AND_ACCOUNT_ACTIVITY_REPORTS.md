# Milestone 183: Account reconciliation details and account activity reports

## Included
- Account cards now show the opening balance, posted income, posted expense, transfer-in and transfer-out components alongside the current balance.
- Negative account balances are formatted using the absolute amount plus a negative sign, avoiding malformed minor-unit formatting.
- Added a date-range account activity query, grouped by account and currency. It reports income, expense, transfer-in, transfer-out and transaction count separately.
- Reports screen now shows account activity for the selected month, year or custom date range.
- CSV, XLSX and PDF report row generation includes the same account activity rows, with account name and currency retained.
- Added Gujarati and Hindi translations for new report labels.

## Calculation and safety rules
- Account current balance remains: opening balance + income - expense + transfer-in - transfer-out.
- Activity report uses the selected UTC interval derived from the selected local calendar boundaries.
- Transfers are not folded into income or expense.
- SQL filters transaction currency to the account currency and groups by account ID and currency code. Different currencies are never combined.
- No financial records are modified or automatically repaired.

## Verification limits
- Python tooling tests are run during packaging.
- Flutter/Dart analysis, Flutter tests, Android/iOS builds and device tests require the Flutter/Dart toolchain and are not claimed unless run.
