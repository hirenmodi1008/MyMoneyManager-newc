# Monthly Financial Reports

## Scope

Adds a profile-scoped monthly Reports screen and dashboard shortcut.

## Included report data

- Income totals and transaction counts.
- Expense totals and transaction counts.
- Net cash flow (income minus expenses).
- Expense breakdown by category, with transaction counts and relative bars.
- Previous/next calendar month navigation and pull-to-refresh.

## Calculation rules

- Uses the active profile's database handle.
- Uses local calendar month boundaries converted to UTC and a half-open
  interval (`occurred_at >= start`, `occurred_at < next month`).
- Excludes soft-deleted transactions.
- Income and expense are aggregated separately; transfers are excluded.
- Category expense totals are grouped by currency and category.
- Different currencies are never added together or converted.
- Archived category names remain available through the historical category
  foreign-key join; missing/null category labels are shown as Uncategorised.

## Not included yet

- Export to CSV/PDF.
- Yearly/custom date range reports.
- Trend comparisons and charts.
- Budget-vs-actual report.
- Automated recurring transaction forecasting.

## Tests added

Source tests cover UTC month boundaries, soft-delete and transfer handling,
currency-separated category grouping, and route/dashboard registration.

Flutter/Dart tests and Android/iOS builds have not been run in this environment.
