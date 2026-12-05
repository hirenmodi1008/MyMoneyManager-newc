# Persistent Notification Operation Journal Milestone

## What is persisted

Schema version 9 adds `notification_operation_log` to each encrypted profile database. The table records only:
- Operation: `reconcile`, `schedule`, or `cancel`
- Outcome: `started`, `success`, `failed`, or `denied`
- UTC timestamp
- Item count

The journal intentionally excludes transaction details, amounts, account names, reminder titles, and notification payloads. It retains only the latest 200 events per profile.

## Integration

`NotificationRuntime` accepts an optional `NotificationOperationJournal`. Supply `SqlCipherNotificationOperationJournal` with a resolver that returns the already-open `ProfileDatabaseHandle` for the requested profile. The resolver must validate the active profile and must not open/unlock a profile or retain handles. Do not construct the journal with a global database resolver that can return another profile's database.

If no journal is supplied, existing in-memory diagnostics continue to work as before. Journal write failures are recorded in in-memory diagnostics and do not block scheduling or cancellation.

## Important meaning of the records

A `schedule/success` event means the notification plugin accepted the scheduling request. It does NOT prove the operating system displayed the notification. The local-notification API does not provide a reliable cross-platform delivered receipt for every notification. This journal therefore tracks scheduling/reconciliation operations, not delivery confirmation.

## Migration and validation

Existing profile databases migrate from schema version 8 to 9 by creating the new table. New profiles create the table at version 9. No existing finance rows are rewritten.

Run:

```bash
python3 -m unittest discover -s test/tooling -v
flutter test test/features/finance/notifications
flutter analyze
```

Flutter commands require the Flutter SDK. Validate migration against a copy of a real version-8 encrypted profile database before release.
