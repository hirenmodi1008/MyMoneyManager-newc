# Milestone 182: Dashboard account balances and currency consistency

## Included
- Dashboard now retains each active account's calculated `AccountBalance` record and displays an account-by-account balance list.
- The existing dashboard overview continues to aggregate balances only within the same currency code. It does not combine unlike currencies or imply an exchange-rate conversion.
- Recent transaction amounts now use the transaction row's saved `currency_code`, rather than always formatting as INR. A legacy/missing currency field falls back to INR for display only.
- Existing monthly income, expense, and net cash-flow summaries remain grouped by currency. Transfers remain excluded from income/expense totals.
- Reports already render currency-specific summary cards and currency-specific trend charts; source-contract tests now protect this dashboard/report consistency.

## Data safety
- No financial records are modified or repaired by this milestone.
- Account balances continue to be calculated by `AccountRepository.allBalances()` from opening balances and active transactions.
- No FX rates or cross-currency conversions are introduced.

## Verification
- Python tooling tests are run when packaging this milestone.
- Flutter/Dart analysis, Flutter tests, platform builds, and device testing require the Flutter/Dart toolchain and are not claimed unless actually run.
