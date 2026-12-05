# Budget Management Improvements

## Added

- Edit an active budget's name, INR limit, and optional expense category.
- Validate positive limits and require a valid, active expense category.
- Preserve the original budget period type and stored start/end timestamps when editing.
- Restore archived budgets.
- Show archived budgets in a separate Budget history section.
- Keep archive as a reversible action rather than deleting budget records.

## Deliberate behavior

The edit form does not change the period type or date range. Changing those fields could rewrite the meaning of historical budget comparisons. A future dedicated period-change workflow should create a new budget period rather than mutate a past one.

Budget history shows archived records and allows restoration. Actual spend remains computed from the budget's configured period and INR transactions.

## Tests added

Source-level tests cover edit persistence, validation, reversible archive/restore, and preservation of period boundaries.

Flutter/Dart tests, analyzer, and Android/iOS builds have not been run because the SDKs are unavailable in this environment.
