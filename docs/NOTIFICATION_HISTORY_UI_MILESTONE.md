# Notification History UI Milestone

## UI changes

The existing Notification diagnostics screen now has two activity sections:
- Recent activity: in-memory diagnostic events for the current app process.
- Saved notification history: latest 100 operational events loaded from the active profile's encrypted SQLCipher database.

The saved section displays operation, outcome, local-formatted time, and item count. It has a refresh action and clear messages when no profile is unlocked or history cannot be read.

## Runtime wiring

The app composition now supplies `SqlCipherNotificationOperationJournal` to `NotificationRuntime`. Its database resolver verifies that the requested profile is the currently active profile and returns only the active database handle. The journal itself also checks handle ownership.

## Privacy

The UI does not display profile IDs, notification IDs, recurring rule IDs, transaction data, account details, notification title/body, or error messages. Saved history stores only operation, outcome, UTC timestamp, and item count, capped at 200 rows per profile. The screen loads at most 100 rows at a time.

## Interpretation

A successful schedule operation means the plugin accepted the scheduling request. It is not proof that Android or iOS displayed the notification. Delivery must still be verified on devices.

## Validation

```bash
python3 -m unittest discover -s test/tooling -v
flutter test test/features/finance/notifications
flutter analyze
```

Flutter validation requires an installed SDK. Profile migration from schema v8 to v9 and the UI must be exercised on a real device before release.
