# Budget vs Actual Report

## Scope

Adds active budget comparisons to the Reports screen.

## Displayed values

- Budget name and configured weekly/monthly/yearly period.
- Configured period date range.
- Actual expense in the budget period.
- Budget limit.
- Remaining amount or overspent amount.
- Progress bar capped at 100% when over budget.

## Calculation behavior

- Uses the existing `BudgetRepository` and each budget's stored period
  boundaries and optional category filter.
- Uses non-deleted expense transactions only.
- The `budgets` table has no currency column and the existing budget creation
  UI labels its limit in INR (₹). To avoid combining different currencies,
  budget actual spend is explicitly restricted to `currency_code = 'INR'`.
- This also corrects the existing `BudgetRepository.spentMinor` calculation
  used by the Budgets screen, which previously summed every currency into a
  rupee-denominated limit.
- Archived budgets are excluded by `list()` default behavior.

## Not included

- Multi-currency budgets. The schema must gain an explicit budget currency
  before those can be supported safely.
- Budget editing, forecasts, notifications, or export.

## Tests added

Source tests cover repository period/category filters, INR-only aggregation,
and the displayed budget/actual/remaining/overspend values.

Flutter/Dart tests and Android/iOS builds have not been run in this environment.
