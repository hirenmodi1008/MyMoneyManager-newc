# Monthly Income and Expense Trends

## Scope

Extends Monthly Reports with six- and twelve-month income/expense comparisons.

## Calculation

- The selected report month is the final month in the trend window.
- Six months is the default; twelve months is selectable.
- Each calendar month's local start and next-month boundary are converted
  independently to UTC.
- Queries use a half-open interval and exclude soft-deleted transactions.
- Income and expense are aggregated separately; transfers are not included.
- Every currency is kept in its own trend series. No FX conversion or
  cross-currency addition is performed.
- Months without activity are represented by zero-valued bars so the timeline
  remains continuous.

## UI

- Paired monthly income and expense bars.
- Separate series card for each currency.
- Month and year labels.
- Horizontally scrollable chart for narrow screens and twelve-month view.
- Six/twelve-month selector reloads the selected reporting window.

## Not included

No percentage-growth claims, forecasts, inflation adjustments, or investment
returns are inferred from transaction history.

## Tests added

Source tests cover range selection, per-month UTC boundaries, soft-delete
filtering, currency separation, and chart labels.

Flutter/Dart tests and Android/iOS builds have not been run in this environment.
