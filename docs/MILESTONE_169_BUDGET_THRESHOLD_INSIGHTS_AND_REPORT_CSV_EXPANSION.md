# Milestone 169: Budget Threshold Insights and Report CSV Expansion

## Scope
- Budget cards in the Budgets screen and Reports screen now distinguish normal usage, approaching the limit (80% or more), and overspending.
- The 80% state is an in-app visual warning only. It does not schedule notifications, create transactions, or mutate budgets.
- Monthly report CSV export now includes the month-by-month income and expense trend series already shown in the report UI.
- CSV export also includes each loaded budget's limit, spent amount, and remaining amount. Budget rows are labeled INR because the existing budget schema has no currency column and the current budget UI is INR-denominated.
- User-controlled category and budget names continue through the CSV formula-injection guard.

## Financial safety
- No database schema or stored financial records changed.
- No currency conversion is introduced.
- Monthly trend rows preserve the report's existing per-currency separation.
- Budget remaining may be negative when overspent; the export preserves that signed value.
- The 80% threshold is computed without multiplying the stored amount by 100, avoiding an unnecessary overflow risk.

## Not included
- PDF and XLSX report generation are not included in this milestone.
- Push notifications for budget thresholds are not included.
- TrackWallet PDF parsing remains dependent on a real sample export for format-specific validation.

## Validation
- `test/tooling/test_milestone_169_budget_report_export.py` covers trend export rows, budget export rows, threshold states, and Gujarati/Hindi translations.
- Full Python tooling suite result is recorded in the milestone delivery report.
- Flutter formatting, analyzer, widget tests, and Android/iOS builds require Flutter SDKs and remain unverified in this environment.
