# Milestone 180: Account currency creation and balance display

## Project direction

The target remains a complete offline-first Flutter Personal & Business Finance Manager for Android and iOS. This milestone returns to core finance functionality instead of extending the Bank SMS workstream.

## Implemented

- Account creation now accepts a three-letter uppercase currency code, defaulting to INR.
- The opening-balance label reflects the selected account currency.
- Account repository validates non-empty account names and three-uppercase-letter currency-code shape before inserting the account.
- Account list cards show the account currency and format opening/current balances with that currency code.
- Account transaction history uses each transaction's own currency code for its amount label.
- Gujarati and Hindi translations were added for the currency controls.
- Existing account records and transaction amounts are not rewritten. Existing accounts retain their stored currency.
- Account currency is not editable after creation in this milestone. This avoids changing the meaning of historical amounts without a controlled conversion workflow.

## Accuracy boundaries

- The code validator checks only the three-uppercase-letter shape. It does not verify membership in the official ISO 4217 registry. The UI displays codes, not localized currency symbols.
- The existing model continues to store amounts in minor units with a two-decimal assumption. This milestone does not add currency-specific decimal scales.
- No foreign-exchange conversion or cross-currency balance aggregation is performed.
- Transaction entry, quick-add account, reports, budgets, dashboard and exports still need a full cross-screen currency consistency pass.

## Verification

- Python tooling suite: 871 tests passed.
- Flutter and Dart SDK were not available. Dart formatting, analyzer, Flutter tests, Android/iOS builds and real-device tests were not run.
