# Milestone 190: Ledger due-date reminders and statement workflow

## Included
- Profile notification snapshots now include outstanding ledger entries that have a due date and belong to a non-archived party.
- Ledger due-date rules are fed through the existing profile-scoped notification planner and coordinator. They share the existing reminder enable switch and lead-time preference.
- Planner assigns a stable profile-scoped notification ID and tags ledger notifications as `ledger_due`, retaining the entry ID in the notification payload.
- Notification text is generic. It does not expose party names or amounts on a lock screen.
- Ledger create, settlement, settlement edit and settlement reversal refresh the active profile's notification schedule. A refresh failure is reported separately and does not roll back or misrepresent the already-saved ledger operation.
- Due reminders are only scheduled when the computed notification instant is in the future. Already-due entries are not scheduled as future alerts; existing daily reminder summary continues to be controlled by its own preference.
- Notification permission remains explicit and user controlled. Profile scoping, stable IDs and existing reconciliation verification are reused.
- Customer/Supplier statement PDF and CSV export already existed in the prior milestone baseline; this milestone preserves those actions rather than adding a duplicate exporter.

## Limitations
- Reminder delivery time is subject to Android/iOS operating-system scheduling and notification permission.
- The current implementation uses the existing global reminder switch and lead-time setting. There is not yet a separate Ledger-only enable/lead-time preference.
- Overdue entries are visible in the overdue report. This implementation schedules upcoming due-date reminders, not repeated post-due escalation notifications.

## SDK verification
Flutter/Dart executables are not available in this environment. The repository's Flutter setup scripts and CI workflow are retained, but Dart formatting, Flutter analyzer/tests and Android build could not be run locally.
