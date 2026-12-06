# Advanced Search & Transaction Filters Milestone

## Included
- Extends the existing transaction history search to search note, account, destination account, category, type, amount, currency, reference code, and counterparty text.
- Transaction type filter: all, income, expense, transfer.
- Account filter includes transactions where the selected account is either the source or destination, so transfers remain discoverable from either account.
- Category filter.
- Inclusive local-calendar From and To date filters.
- Minimum and maximum amount filters, parsed as minor currency units with up to two decimal places.
- Clear filters action.
- Filters are applied to the active profile's already loaded transaction history and do not change transaction data.

## Accuracy notes
- Deleted transactions remain excluded because the existing repository list excludes Bin rows.
- Transfers remain a distinct transaction type and are not relabeled as income or expense.
- No currency conversion is performed. Amount range comparisons use stored minor-unit values; for mixed-currency histories, apply currency in the search text as an additional narrowing filter.
- The screen currently loads up to 5,000 active transactions before applying these filters. Server/database-side pagination and filtering are a future improvement.

## Verification
- ZIP integrity checked.
- Flutter build, analyzer, and automated tests were not run because Flutter SDK is unavailable in this environment.
