# Milestone 145: Financial summary consistency

## Delivered

- Dashboard account balances now use one grouped SQL aggregation instead of issuing one balance query per account.
- The grouped balance calculation includes opening balance, income, expense, transfer-in and transfer-out, and excludes soft-deleted transactions.
- Only active accounts are included in the dashboard's current-balance total, matching the account list's active-account scope.
- Dashboard and Reports now share `TransactionRepository.cashFlowTotalsByCurrency` for monthly income and expense sums. The shared result also includes transaction counts for Reports.
- Reports category totals now use a shared repository query, with deleted transactions excluded and uncategorised expenses retained as their own group.
- Report trend months use the same canonical monthly cash-flow aggregation as the dashboard and selected-month report.
- Currency totals remain separate. No conversion or cross-currency addition is performed.

## Reconciliation coverage

A SQLite in-memory integration test executes the account-balance SQL literal from the Dart repository against opening balances, income, expense, transfers, a deleted transaction and an archived account. Source-contract tests verify Dashboard and Reports call the shared aggregate methods.

## Validation boundary

Python tests execute the SQL against SQLite and verify repository/UI wiring. Flutter/Dart analyzer, Flutter widget tests, application-level SQLCipher integration and Android/iOS device testing still require the Flutter/Dart SDK and a running app; these are not claimed.
