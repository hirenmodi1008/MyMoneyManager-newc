# Notification App Integration Milestone

## Integrated

- `MyMoneyManagerApp` now owns one process-wide `NotificationRuntime` and a `FlutterLocalNotificationsGateway`.
- The runtime snapshot loader reads recurring rules and the notification-preferences row only from the requested, currently active profile database handle.
- `ProfileAccessScope` exposes the runtime to profile and finance screens without introducing a second runtime instance.
- Successful profile unlock and profile creation activate the corresponding notification profile. Native notification initialization failures do not undo a successful profile unlock or creation.
- App resume triggers a best-effort reconciliation.
- App-session lock deactivates the active profile's pending notifications before closing the profile database. Database closure remains in a `finally` block if native notification cancellation fails.
- Recurring rule refreshes and preference saves trigger reconciliation.
- Saving enabled notification preferences is an explicit user action that requests OS notification permission. Saving disabled preferences reconciles and cancels managed schedules.

## Safety and boundaries

- The runtime does not read transaction tables and does not include financial amounts, account names, or notes in notification payloads.
- Permission is not requested during app startup, profile unlock, app resume, or routine reconciliation.
- Notification integration failures are contained so they do not block profile access or persistence of recurring rules/preferences.
- The repository snapshot still does not contain a complete generated Android Flutter runner (manifest/Gradle/settings/MainActivity) or an iOS Runner/Xcode project. Consequently Android manifest receivers/permissions, Gradle desugaring, iOS notification capabilities, and platform builds cannot be completed or verified in this milestone.
- Actual device notifications are not claimed as working until the complete platform runner projects are generated, configured, built, and tested on devices.

## Validation

- Static integration assertions are run when packaging this milestone.
- Flutter/Dart formatter, analyzer, unit/widget tests, Android build, iOS build, and physical-device tests remain unverified because Flutter/Dart SDKs and native runner projects are unavailable in this environment.
