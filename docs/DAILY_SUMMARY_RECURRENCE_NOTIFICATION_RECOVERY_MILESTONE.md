# Daily Summary Recurrence and Notification Recovery

## Daily summary recurrence

Daily summary now uses a rolling 30-day schedule window. Each calendar day gets a distinct deterministic notification ID and a date-only payload marker. The schedule is created as one-shot local notifications, not as a repeating OS alarm.

When the app resumes, its existing lifecycle hook runs notification reconciliation. This replenishes the rolling window and cancels stale summary IDs. The Android local-notifications boot receiver is declared to restore scheduled notifications after reboot, subject to plugin and OS behavior.

## Why a rolling window?

A one-shot delivery callback is not guaranteed to run while the app is terminated. Pre-scheduling multiple future dates avoids relying on such a callback every morning. Reconciliation on app resume extends the window again.

## Recovery behavior

- Profile activation: rebuilds schedules from the unlocked profile database.
- App lock: suspends runtime access to the encrypted database without cancelling OS-scheduled notifications.
- App resume: reconciles the active profile and replenishes the 30-day window.
- Android reboot/package replacement: manifest declares the plugin boot receiver.
- Permission denied: reconciliation cancels managed notifications; enabling permission later requires a user action or a later reconciliation.
- App lock/background: database access is suspended but already scheduled generic notifications remain pending, so they can fire while the app is locked.
- Profile switch after suspension: the previously suspended profile's notifications are cancelled before the new profile is reconciled.

## Known limits

- If the app is not opened for more than 30 days, the rolling window can expire. There is no background Dart worker that guarantees replenishment.
- iOS background delivery and Android OEM battery/force-stop behavior require physical-device QA.
- The Android boot receiver declaration is source-level only until an Android build and reboot test are performed.
- Each summary is a one-shot scheduled event. No delivery receipt is recorded.
- Summary notification text is generic and does not include financial amounts or account details.

## Validation

Dart tests cover 30/31-day window size, local date/time, stable unique IDs, and stale ID cancellation. Run after Flutter is installed:

```bash
flutter test test/features/finance/notifications
flutter analyze
```

Python source checks validate the rolling planner and resume hook, but do not execute Dart or native code.
