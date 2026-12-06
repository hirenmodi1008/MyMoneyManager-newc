# Milestone 186: Ledger currency-aware entry and display

## Included
- New ledger entries now offer currency codes derived from active accounts in the current profile, instead of silently forcing INR.
- INR is the default only when it is among the available account currencies; otherwise the first sorted available currency is selected.
- The amount label follows the selected currency.
- Repository validation rejects non-positive amounts and currency values that do not match the three-uppercase-letter currency-code shape.
- Ledger overview totals remain grouped by currency and now display the currency code with every amount.
- Party summary rows, statement activity, outstanding amount, settlement amount and settlement history use currency-aware amount labels rather than always displaying the rupee symbol.
- Existing settlement account matching remains enforced by the repository. No FX conversion or cross-currency netting is introduced.

## Safety and scope
- Ledger entries remain independent of account balances until a settlement is recorded.
- Settlement still requires an active account whose currency exactly matches the ledger entry currency.
- This milestone does not change historical ledger records or automatically convert existing INR entries.
- Minor-unit handling remains two decimal places; this is not full ISO 4217 exponent support.

## Verification limits
- The complete Python tooling suite is run at packaging time.
- Flutter/Dart analysis, Flutter tests, Android/iOS builds and device testing are not claimed when the SDK is unavailable.
