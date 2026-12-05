# Milestone 179: Currency-safe transaction history

## Scope

This milestone corrects currency handling in transaction history. It does not introduce foreign-exchange conversion or change stored financial values.

## Changes

- Transaction history amount labels now format each row using that transaction's validated three-letter currency code rather than always showing the rupee symbol.
- The transaction detail sheet uses the same per-transaction currency-aware formatter.
- Advanced filters now include a currency selector populated from account currency codes.
- Minimum and maximum amount filters are disabled until one currency is selected. The selected currency is sent to the repository query.
- `TransactionRepository.searchPage` validates currency codes and applies the currency predicate before pagination.
- Repository callers cannot combine amount bounds with an all-currency query. This prevents comparing raw minor-unit amounts across different currencies.
- Clearing filters resets the currency selection and amount bounds.
- English fallback remains available; Gujarati and Hindi strings were added for the new controls.

## Important limitations

- Amounts remain stored in minor units with the existing two-decimal assumption. This milestone does not implement currency-specific minor-unit scales.
- No exchange rates, conversion, consolidated cross-currency totals, or currency revaluation are performed.
- Currency choices are derived from account currency codes. A currency with transactions but no account represented in the account list may not appear in the selector.
- This is limited to transaction history and its detail view. Other screens may still have INR-specific display assumptions and need a separate systematic currency audit.
- No financial records or database schema are changed.

## Verification

- Python tooling suite: 867 tests passed.
- Flutter/Dart formatter, analyzer, widget tests, Android/iOS builds, and real-device testing were not run in this environment.
