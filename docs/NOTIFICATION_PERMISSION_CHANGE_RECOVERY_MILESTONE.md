# Notification Permission Change Recovery Milestone

## Change

The notification settings screen now observes app lifecycle resume events.
When the user leaves the app to change notification permission in Android or
iOS settings and returns, the screen reads the current OS permission again and
updates its permission indicator.

After the explicit in-app permission request, the screen also reads permission
state back from the platform rather than treating the request method's return
value as the only displayed state.

## Scheduling recovery

The runtime's permission request path reconciles the active profile after
either grant or denial. App resume also triggers active-profile reconciliation.
The coordinator checks current permission: denied permission removes the
profile-managed pending requests; granted permission rebuilds the desired
schedule. These are separate from the settings screen's visual status refresh.

## Limitations

A permission status read confirms the platform's current permission state, not
notification delivery. Some OS changes may be reflected only after the app
resumes. iOS provisional/partial authorization and Android OEM-specific
notification behavior still need validation against the actual plugin version
and physical devices.

## Validation

Python source-contract tests cover lifecycle observer registration/disposal,
permission read-back, and the existing runtime reconciliation hooks. Flutter
SDK, Android SDK/ADB, and Xcode/CocoaPods are unavailable in this environment;
Dart tests, Flutter analysis, platform builds, and physical-device tests remain
outstanding.
