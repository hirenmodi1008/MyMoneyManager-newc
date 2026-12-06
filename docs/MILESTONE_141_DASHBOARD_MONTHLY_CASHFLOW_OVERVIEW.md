# Milestone 141: Dashboard monthly cash-flow overview

## Main application focus
This milestone returns to the core Money Manager experience: understanding income, expenses, and net cash flow from the dashboard.

## Included
- Dashboard defaults to the current calendar month.
- Previous/next month controls allow reviewing historical months.
- Future months are blocked.
- Income and expense totals are loaded for the selected calendar month.
- Net cash flow is calculated as income minus expense separately for each currency.
- No exchange-rate conversion is performed between currencies.
- Current account balances remain current balances, not historical month-end balances.
- Recent transactions remain the latest transactions and are not restricted to the selected month.
- Transfers remain excluded from income/expense/net cash-flow totals.

## Validation
Python source-contract tests verify month boundaries, navigation, future-month blocking, and per-currency net calculation. Flutter/Dart SDK is unavailable here, so Dart analysis, Flutter tests, platform builds, and device tests remain pending.
