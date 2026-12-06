# Notification End-to-End Integration Review

આ review માં notification preferences, profile lifecycle, runtime, scheduler, native adapter અને diagnostics UI ના source connections તપાસ્યા.

## Integration map

| Area | Source connection | Review result |
|---|---|---|
| Preference persistence | Recurring screen -> profile database repository | Connected |
| Permission status | Diagnostics screen -> runtime -> platform gateway | Connected |
| Permission prompt | User action -> runtime -> platform gateway | Connected |
| Profile activation | Profile open/create -> notification runtime | Connected |
| Profile deactivation | App lock -> runtime cancellation | Connected |
| App resume | Flutter lifecycle resumed -> runtime reconciliation | Connected |
| Schedule planning | Profile rules/preferences -> deterministic planner | Connected |
| Native scheduling | Planner output -> local notification plugin | Connected in source |
| Diagnostic events | Reconciliation coordinator -> bounded in-memory buffer -> diagnostics screen | Connected |
| Daily summary recurrence | Planner schedules next summary once | **Incomplete: no automatic re-arm after it fires** |

## Fix included in this review

Notification preference save previously requested OS permission whenever the setting was ON, even if permission was already granted. The flow now checks existing permission first and requests only when it is not already granted.

The success message was also made more precise. It reports that a scheduling request completed, not that a notification was delivered or that delivery is guaranteed.

## Confirmed limitations / open items

1. **Daily summary is currently one-shot.** Planner creates only the next summary event. The adapter does not configure a daily repeating trigger and no delivery callback re-arms it. Therefore the UI wording may suggest a daily summary, but reliable daily repetition is not implemented yet.
2. The diagnostics screen shows OS permission and in-memory operation events. It does not show a verified pending-notification list or actual delivery receipt.
3. Android uses inexact scheduling. Exact minute delivery is not guaranteed.
4. Reconciliation errors are recorded and rethrown, but there is no persistent retry queue or user-visible failure state on the recurring preferences screen.
5. Native plugin wiring is source-level only until Flutter packages resolve and Android/iOS builds run.
6. iOS and Android physical-device delivery, reboot restore, permission revocation, force-stop behavior, timezone changes and DST have not been tested here.

## Automated checks

The added Python source-integration tests check permission request ordering, lifecycle/profile wiring, native scheduling calls, and the one-shot daily-summary limitation. They do not replace Dart tests or physical-device QA.

Run when Flutter is installed:

```bash
flutter test test/features/finance/notifications
flutter analyze
bash tooling/run_notification_qa.sh
```

## Release status

**Not release-ready.** Flutter SDK, Android SDK, ADB and Xcode are not installed in the current build environment. No APK, iOS build, or actual notification delivery has been verified.
