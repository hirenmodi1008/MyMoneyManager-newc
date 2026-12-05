# Native Platform Identity & Notification Setup Milestone

## Development application identity

The development identifier selected for both platforms is:

`com.hirenmodi1008.mymoneymanager`

This is a development choice, not a verified Play Store or App Store availability result. Once an app is published, changing its Android application ID or iOS bundle identifier generally means publishing a separate app rather than updating the existing store listing.

## Android configuration added

- Android application namespace and application ID are set to `com.hirenmodi1008.mymoneymanager`.
- Android `MainActivity` uses the matching Kotlin package.
- `compileSdk` is set to 35, meeting the documented minimum for `flutter_local_notifications` 19.5.0.
- Core library desugaring is enabled for scheduled notification compatibility.
- `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, and `VIBRATE` permissions are declared.
- Scheduled notification and boot rescheduling receivers are declared.
- Exact-alarm permissions are intentionally not requested. The app currently uses inexact scheduling.
- A dedicated small notification icon is provided.

## iOS configuration added

- `AppDelegate.swift` assigns `UNUserNotificationCenter.current().delegate` and registers Flutter plugins.
- A base `Info.plist` for the Runner target is included.
- The chosen bundle identifier is documented as `com.hirenmodi1008.mymoneymanager`.

## Time-zone initialization

The notification adapter initializes the IANA time-zone database before using `TZDateTime`. The planner currently computes a local wall-clock `DateTime` and the adapter converts that exact instant to UTC for scheduling. It does not hardcode India as the device time zone.

## Explicitly incomplete native project generation

This source snapshot did not contain a complete Flutter-generated Android or iOS project. Flutter and Dart SDKs are not installed in the build environment, so this milestone adds native configuration files but does not claim a complete buildable platform project.

Still required on a machine with Flutter installed:

1. Generate/merge the standard Flutter platform scaffolding (`flutter create --platforms=android,ios --org com.hirenmodi1008 .`) after backing up the current native files.
2. Confirm the generated Android Gradle wrapper files and local SDK paths.
3. Confirm the iOS `Runner.xcodeproj`, workspace, Podfile, storyboards, asset catalog, and signing settings.
4. Set the iOS Runner target's `PRODUCT_BUNDLE_IDENTIFIER` to `com.hirenmodi1008.mymoneymanager` in Xcode.
5. Run `flutter pub get`, `flutter analyze`, `flutter test`, and Android/iOS builds on supported host machines.
6. Test notification permission, delivery, reboot restoration on Android, and permission/delivery on a physical iPhone.

Do not publish this development identity until its store availability and ownership are checked. Configure a real release signing key before distribution; debug signing is not a release strategy.

## Validation performed in this environment

- Source/configuration assertions: PASS (see milestone verification script output).
- XML parsing for Android manifest, Android vector drawables, and iOS plist: PASS.
- Flutter analyzer/tests and Android/iOS builds: NOT RUN (Flutter/Dart SDK and native build toolchains unavailable).
- This milestone is native configuration scaffolding, not proof of device notification delivery.
