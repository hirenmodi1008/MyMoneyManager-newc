# Milestone 195: Currency-aware budgets

## Product goal

Continue building the complete offline-first Flutter Personal and Business
Finance Manager for Android and iOS. This milestone corrects budget accounting
for profiles that use more than one currency.

## Issue corrected

The previous budget spending query hard-coded `currency_code = 'INR'`, and
budget creation and display also assumed rupees. That could make a non-INR
budget compare its limit against the wrong set of transactions.

## Changes

### Finance schema v15

- Added `budgets.currency_code` with an uppercase three-letter currency check.
- Fresh profile databases create the field directly.
- Existing v14 profile databases receive an additive migration.
- Existing budgets retain their prior meaning through the migration default
  `INR`; no existing budget rows are rebuilt or rewritten.

### Budget repository and UI

- New budgets store the selected currency.
- Currency choices are derived from active accounts in the current profile.
- Existing budgets can be edited to another available currency.
- Spend totals filter by the budget currency, active expense rows, configured
  period boundaries and optional category.
- Older callers that omit currency when updating a budget preserve the
  existing currency rather than silently resetting it to INR.
- Budget list labels show the currency and amount in that currency.

### Reports and preferences

- Budget-vs-actual report cards and CSV/PDF report rows retain each budget's
  currency instead of labeling all budget amounts as INR.
- Budget period dates now use the configured display date format.
- No currency conversion or cross-currency summation is performed.

### Financial integrity

- The read-only budget configuration audit now flags malformed currency codes.
- No financial records are automatically repaired or changed by the audit.

## Verification

- Python tooling suite: 968 tests passed after all milestone changes.
- SQLite regression coverage verifies that v14 budgets migrate with INR as
  their default and that USD budget spending excludes INR, deleted, income,
  and unrelated-category rows.
- Dart regression tests were added for repository, UI, report, and schema
  behavior. They have not been run in this workspace.
- Flutter/Dart SDK is unavailable here, so Dart formatting, analyzer, Flutter
  tests, Android build and iOS build remain unverified.

## Safety and compatibility

- Existing budget amounts and date boundaries are preserved.
- Existing v14 budget rows are interpreted as INR after migration, matching
  the former UI and calculation behavior.
- Changing a budget's currency is an explicit user action in the edit dialog.
- No automatic posting, currency conversion, or financial-data repair is added.
