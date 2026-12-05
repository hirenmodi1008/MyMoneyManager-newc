# Notification Runtime Lifecycle Milestone

## Added

- Added `NotificationRuntime` as the application-facing orchestration layer above the native gateway and profile-scoped reconciliation coordinator.
- Added a profile snapshot loader contract. The host application supplies recurring rules and notification preferences from the currently unlocked profile's encrypted database.
- Added explicit runtime operations for initialization, profile activation, profile deactivation, app resume, settings/rule refresh, and user-initiated permission requests.
- Serialized lifecycle operations so a profile switch cannot interleave with an in-flight reconciliation. Switching profiles cancels only pending notifications owned by the previous profile before reconciling the next profile.
- Profile deactivation cancels that profile's pending notifications before the caller closes/locks its database.
- Permission is never requested by initialization, activation, resume, or refresh. It is requested only through the explicit `requestPermission` method.
- Added tests for initialization/reconciliation without a permission prompt, profile-scoped cancellation on profile switch, and explicit permission request behavior.

## Integration boundary

This milestone provides the lifecycle runtime but does not wire it into `MyMoneyManagerApp`, the profile unlock/lock UI, recurring CRUD callbacks, or app lifecycle observer. Those integration points must be connected only after the full native Android and iOS runner projects are present and can be built. The current project snapshot still lacks the Android manifest/Gradle runner files and the iOS Runner project. Therefore no claim is made that device notifications are active.

The host integration must:

1. Construct one `NotificationRuntime` for the app process.
2. Load rules and preferences through `RecurringRepository` using the requested profile's already-open `ProfileDatabaseHandle`.
3. Call `activateProfile` only after successful profile database unlock.
4. Call `deactivateProfile` before profile database lock/close.
5. Call `refreshActiveProfile` after recurring rule or notification preference changes.
6. Call `onAppResumed` from the app lifecycle observer.
7. Call `requestPermission` only from a user action in notification settings.

## Validation

- Added three runtime unit tests. They have not been executed because Flutter/Dart SDKs are unavailable in this environment.
- Static source checks and ZIP integrity checks were run for this milestone.
- Dependency resolution, Dart formatting/analyzer, Android build, iOS build, and physical-device notification tests remain unverified.
