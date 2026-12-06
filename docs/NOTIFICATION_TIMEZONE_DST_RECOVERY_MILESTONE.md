# Notification Timezone and Daylight-Saving Recovery Milestone

## Existing behavior verified and clarified

- Recurring due timestamps are persisted as UTC instants. The planner converts
  each due instant to the device's current local timezone before applying the
  configured lead interval.
- Daily summaries are generated from local calendar date components and the
  configured `HH:mm` wall time. The planner does not add fixed 24-hour
  durations to create future summary dates.
- The app already reconciles the active profile when it resumes. Reconciliation
  rebuilds the rolling summary window and re-schedules deterministic IDs using
  the device's current timezone.

## Tests added

Dart unit tests now cover:
- A UTC recurring due instant retains the same absolute instant when converted
  to local time and the lead interval is applied.
- Each planned daily summary retains its configured local hour/minute and
  advances by calendar date.
- App resume reloads the active profile snapshot and schedules the current
  desired plan again.

## Important limitation

Pending notifications are one-shot absolute instants. If the device timezone
changes while the app is not running, an already-pending notification may fire
at the old absolute instant before the app gets a chance to resume and
reconcile. This milestone does not add a native timezone-change receiver that
can safely reopen the encrypted profile database and rebuild schedules in the
background. For reliable local wall-clock behavior after a timezone change,
the app must be opened/resumed so it can reconcile. DST transitions while the
app remains closed have the same limitation for already scheduled absolute
instants.

The timezone package is initialized for UTC absolute scheduling; local
conversion is performed by Dart's device-local `DateTime` implementation.
Physical-device tests are required to verify platform behavior.

## Validation status

Python source-contract tests can run in this environment. Flutter SDK,
Android SDK/ADB, and Xcode/CocoaPods are unavailable, so the added Dart tests
have not been executed, and Flutter analysis, platform builds, and physical
DST/timezone delivery tests remain outstanding.
