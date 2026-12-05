# Local Notification Adapter and Reconciliation

## Added

- Added `flutter_local_notifications` 19.5.x, whose documented minimum Flutter SDK is 3.22 and Dart SDK is 3.4, matching this project's declared lower bounds.
- Added the direct `timezone` dependency and a native adapter for Android/iOS. Scheduled instants are converted to UTC `TZDateTime` values, preserving the planner's absolute instant without assuming the device timezone name.
- Notification permission requests are explicit. Initialization does not request permission. Android requests POST_NOTIFICATIONS through the plugin; iOS requests alert and sound permission only.
- Uses inexact-while-idle scheduling, avoiding an unnecessary exact-alarm permission request.
- Adds profile-filtered pending-notification discovery and reconciliation. Stale notifications for the current profile are cancelled; desired notifications are scheduled; permission denial cancels notifications owned by that profile.
- Notification text and payload remain generic and do not expose amount, currency, account, category, or note details.

## Platform integration remains incomplete

The checked-in project snapshot contains only `android/app/proguard-rules.pro`; it does not contain `AndroidManifest.xml`, Gradle wrapper/build files, `MainActivity`, or an `ios/Runner` project. The adapter therefore cannot be wired into a complete native application or device-tested from this snapshot. The Android manifest must declare the scheduled-notification receiver and `RECEIVE_BOOT_COMPLETED` permission. The iOS AppDelegate must install the notification-center delegate. The app startup must call adapter initialization, and profile/recurring/preference changes plus app resume must call reconciliation.

This milestone adds the adapter and coordinator source, but does not claim that notifications are live in a built Android or iOS app. No startup or UI permission prompt was wired because the native projects and lifecycle integration points are absent.

## Validation

- Static source checks are included for adapter permission behavior and privacy constraints.
- Coordinator tests cover successful scheduling, stale-ID cancellation, and permission-denied cleanup.
- Flutter/Dart tests, dependency resolution, formatting, analysis, Android build, iOS build, and device notification tests were not run because Flutter/Dart SDKs and complete native project configurations are unavailable in this environment.
