# Milestone 198: Configurable budget alert thresholds

## User-visible changes

Notification Settings now allows the user to configure two budget alert
thresholds:
- Warning threshold: 50%, 60%, 70%, 75%, 80%, 85%, 90%, or 95%.
- Higher threshold: 80%, 85%, 90%, 95%, or 100%.

The warning threshold must always be lower than the higher threshold. The
selection controls filter their available values to preserve that rule.
Threshold controls are disabled when the profile's notification switch is off.

Gujarati and Hindi labels and helper text are included.

## Storage and migration

- Profile finance schema is now v17.
- `notification_preferences.budget_warning_percent` defaults to 80.
- `notification_preferences.budget_limit_percent` defaults to 100.
- Existing v16 profiles receive both columns through additive migration.
- Each profile stores its own values inside its encrypted database.
- Existing users retain the prior 80% and 100% behavior after upgrade.

## Scheduling behavior

- Budget threshold evaluation uses the saved profile-specific values.
- Integer arithmetic is used for exact comparisons without floating-point
  rounding.
- Existing queued alert state is retained only for thresholds that remain
  configured. Changing threshold preferences allows obsolete pending alerts
  to be removed during reconciliation.
- Budget currency, category, active period, and deleted-transaction filters
  from Milestone 197 remain in effect.
- Alert state remains unique by budget, period start, and threshold.

## Safety

- Threshold changes do not change budget limits or transactions.
- Alerts are based only on already-saved expenses.
- No automatic transaction creation, settlement, or balance adjustment occurs.
- Notification permission and the profile-wide notification switch remain
  authoritative.

## Verification

- Python tooling suite: 1,003 tests passed.
- SQLite tests exercise both fresh and migration column definitions, defaults,
  and database constraints.
- Dart source regression tests cover v17 migration and preference integration.
- Dart/Flutter SDK remains unavailable in this environment. Dart formatting,
  analyzer, Flutter tests, Android/iOS builds, and device-level notification
  delivery have not been run.
