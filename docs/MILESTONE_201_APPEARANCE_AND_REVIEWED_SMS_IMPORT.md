# Milestone 201: Device Appearance and Reviewed SMS Import

## Scope
This milestone continues from the exact Milestone 200 project archive. It adds a device-level System/Light/Dark appearance setting and a clipboard-assisted path for the existing bank-SMS review workflow.

## Changes

- Added `AppThemePreferences`, persisted with Flutter Secure Storage under `app_theme_mode`.
- Supported values are exactly `system`, `light`, and `dark`. Invalid values are rejected. Missing or unknown stored values resolve safely to System.
- The root app listens to the theme notifier, so a saved selection applies immediately across the app. System remains the default.
- Added the appearance selector and Gujarati/Hindi labels to Settings. The preference is device-level and independent of the selected finance profile.
- Added a Paste from clipboard action to the bank SMS import screen. Clipboard contents remain in the review screen and are not saved as transactions by pasting.
- Preserved explicit review-before-save and duplicate checks. No SMS inbox permission was added. Android inbox auto-detection remains unimplemented; this is intentional pending a compliant, user-approved acquisition design.
- Added Python source regression tests and a Dart source test for the new appearance wiring.

## Validation

- Python tooling suite: 1,020 tests passed.
- Dart test added: `test/features/settings/app_theme_preferences_source_test.dart`.
- Dart/Flutter tests, formatter, analyzer, Android/iOS builds and device verification were not run because Flutter/Dart SDK is not available in this environment.
- Python tests verify source wiring and policy guardrails. They do not substitute for Dart compilation or runtime tests.
- No finance profile data, transactions, balances, budgets, or ledgers were modified by this milestone.

## Remaining known release gates

- Install/provision Flutter SDK and run format, analyzer, all Dart tests and Android/iOS builds.
- Exercise theme persistence and live switching on Android and iOS devices.
- Bank SMS import still requires manual paste/share-in by the user. No automatic inbox listener is claimed.
- Restore execution remains gated pending durable journal integration and crash/rollback/device verification.
- TrackWallet CSV compatibility still needs validation against real user exports.
