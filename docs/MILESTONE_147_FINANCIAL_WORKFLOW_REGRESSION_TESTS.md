# Milestone 147: Financial workflow regression tests

## Delivered

Added an automated Python/SQLite regression suite that executes the exact SQL literals extracted from the Dart `AccountRepository.balance`, `AccountRepository.allBalances`, and `TransactionRepository.cashFlowTotalsByCurrency` methods.

Coverage includes:
- Single-account balance compared with batched balances for each active account and multiple currencies.
- Income amount edit, soft delete and restore effects on account balance, including protection against duplicate rows in the scenario.
- Expense amount edit, soft delete and restore effects on account balance.
- Transfer amount edit, source/destination balance movement, and preservation of combined balance.
- Soft-deleted transfers no longer affect either account.
- Monthly cashflow excludes transfers and deleted transactions, and keeps currencies separate.
- Source-contract checks for transaction edit/delete/restore audit events and ledger settlement reversal behavior.

## Test boundaries

The SQL integration tests run the exact balance and cashflow query text from the Dart repository against SQLite fixtures. The mutation scenarios apply equivalent SQL state changes to fixture records; they do not invoke Dart repository methods. Ledger reversal checks verify the repository's reversal safeguards and accounting updates in source, not a live Dart/SQLCipher transaction. Flutter/Dart SDK, app build, widget, device and SQLCipher runtime tests are not available in this environment and are not claimed.
