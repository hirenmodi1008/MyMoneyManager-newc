# Milestone 188: Customer/Supplier and account-wise Ledger reports

## Included
- Added `LedgerRepository.accountSettlementSummaries()` to group completed, non-reversed settlements by account, currency and ledger direction.
- Existing `partySummaries()` supplies outstanding receivable/payable balances grouped by party and currency. The report deliberately skips the null-currency summary row used for parties without ledger entries.
- Added a Ledger screen report action with two sections:
  - Party-wise receivable and payable outstanding, by currency.
  - Account-wise completed settlement totals, by currency and received/paid direction.
- Account status is displayed so historical settlements in archived accounts remain visible rather than disappearing from the report.
- Added CSV export containing party outstanding and account settlement records, UTF-8 BOM and quoted cells.
- Reversed settlements are excluded from account settlement totals. Currencies are never combined or converted.

## Accounting interpretation
- Outstanding is assigned to the customer/supplier party and currency, not to an account, because an unpaid ledger entry has no payment account.
- Account-wise values are cash movements from completed settlements only.
- This report does not infer current account balance or calculate foreign-exchange values.

## SDK status
- The pinned Flutter/Dart setup scripts and GitHub Actions workflow from Milestone 187 are retained.
- The current environment still has no Flutter/Dart executable and cannot resolve the official Flutter distribution host. Flutter formatting, analysis, tests and Android build therefore remain unverified in this environment.
