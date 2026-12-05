# Notification Device QA and Reliability Milestone

## Purpose

This milestone adds a repeatable, read-only Android evidence capture script and a manual cross-platform test protocol. It does not claim that OS delivery is verified. Device behavior must be observed on actual supported Android and iOS versions.

## Android evidence capture

From the project root, connect an authorized Android device with USB debugging enabled and run:

```bash
bash tool/capture_notification_device_qa.sh
```

Optionally provide an output directory:

```bash
bash tool/capture_notification_device_qa.sh /tmp/mmm-notification-qa
```

The script captures package/permission state, notification service state, alarm manager state, app-ops, device-idle state, timezone, and app process status. It is read-only: it does not change permissions, alarms, app data, process state, or device state. Review captured dumps for device-specific information before sharing them.

## Required manual test protocol

Use a non-production test profile with generic test reminders. Record OS version, device model, app build, timezone, notification permission state, expected fire time, observed fire time, and pass/fail for each run.

| Scenario | Procedure | Expected result / acceptance |
|---|---|---|
| Fresh install permission | Install, deny notification permission, open notification settings | App remains usable; no claim of scheduled delivery while denied |
| Permission granted later | Grant permission in system settings, reopen app and activate profile | Reconciliation schedules currently eligible reminders |
| Permission revoked | Schedule a reminder, revoke permission in system settings | No delivery is expected while denied; after granting and reopening, reconciliation restores eligible reminders |
| Reboot | Schedule a reminder, reboot device, wait for due time | Reminder is restored and delivered by OS; record actual result per OS/OEM |
| Timezone change | Schedule a reminder, change device timezone, reopen app | Reconciliation uses the device's current local timezone; verify the intended local wall-clock time |
| App locked/background | Schedule reminder, lock app and background it | Already scheduled generic notification remains eligible to fire; encrypted database stays suspended |
| Force-stop | Schedule reminder, force-stop from system settings, wait, then relaunch | Treat force-stop delivery as OS-dependent; after manual relaunch, reconciliation repairs the schedule |
| Profile switch | Schedule reminders in profile A, lock/suspend, activate profile B | Profile A notifications are cancelled; only profile B's managed reminders remain |
| 30-day summary window | Enable daily summary and reconcile | 30 distinct one-shot dates are scheduled; opening app later replenishes the rolling window |
| Long inactivity | Leave app unopened beyond the scheduled window | Document that the one-shot window can expire; no guaranteed background replenishment exists |

## Test execution record

For every scenario, retain:
- Date/time and timezone
- Device model and OS version
- App version/build number
- Initial permission and battery-optimization state
- Expected and observed notification time
- Result: PASS / FAIL / BLOCKED
- Relevant evidence file names from the capture script
- Notes on OEM battery controls or OS restrictions

Do not classify a scenario as PASS based only on source inspection or a successful build. A visible notification at the expected time is required for delivery scenarios.

## Platform limitations and interpretation

- Android alarm and notification dumps are diagnostic evidence, not proof of future delivery.
- Android force-stop can prevent app alarms/receivers until the user launches the app again. Do not promise delivery during force-stop.
- Android OEM battery management may delay or suppress background work.
- iOS requires equivalent manual tests on physical devices. Simulator results are not sufficient for final delivery claims.
- A one-shot rolling 30-day daily-summary window can expire if the app is not opened and reconciled for longer than 30 days.
- Current notification diagnostics are bounded in-memory operational events, not durable delivery receipts.
- Exact-minute delivery is not guaranteed because scheduling uses inexact allow-while-idle behavior.

## Validation commands

```bash
python3 -m unittest discover -s test/tooling -p 'test_notification_device_qa.py' -v
python3 -m unittest discover -s test/tooling -v
flutter test test/features/finance/notifications
flutter analyze
```

The first two commands can run without Flutter. The Flutter commands require a configured Flutter SDK. Native delivery scenarios require physical-device testing.
