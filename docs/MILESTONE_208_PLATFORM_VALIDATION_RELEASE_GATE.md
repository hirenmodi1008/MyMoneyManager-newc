# Milestone 208: Platform Validation and Release Gate

## Scope

Use the Milestone 207 project archive as the only baseline. Make the pinned Flutter validation path repeatable, align local verification with CI, inspect Android/iOS prerequisites, and record exact commands/results. Do not claim a platform build without actually running it.

## Baseline and inspection

- Baseline: `MyMoneyManager_M207_Integrated_Finance_Audit.zip`.
- Baseline ZIP: 1,063 entries; `ZipFile.testzip()` returned `None`.
- Permanent `PROJECT_MASTER_PLAN.md` was read in full before work.
- Pinned Flutter version: `3.38.5`.
- Existing CI already had separate Ubuntu Android and macOS iOS jobs, but local `scripts/verify_flutter.sh` did not match CI: it omitted integration-test formatting, fatal-info analyzer mode, iOS simulator build and an explicit platform selection interface.
- Android archive inventory lacked `android/gradlew` and `android/gradle/wrapper/gradle-wrapper.jar`, despite retaining `gradle-wrapper.properties`. The Android build preflight correctly reports these as missing.

## Changes

1. Reworked `scripts/verify_flutter.sh` with explicit `--checks`, `--android`, `--ios` and `--all` targets.
2. Added strict comparison of the installed Flutter framework version with `.flutter-version`.
3. Unified local and hosted checks: dependency resolution, Dart formatting over `lib`, `test` and existing `integration_test`, `flutter analyze --fatal-infos`, and `flutter test --reporter expanded`.
4. Android target now fails closed unless an Android SDK and Java are present. If wrapper files are absent, it generates only the Gradle wrapper launcher and JAR from the pinned Flutter SDK's own `flutter create` template, preserving this project's Gradle wrapper properties, then runs `flutter build apk --debug`.
5. iOS target fails closed unless running on macOS with Xcode command-line tools and CocoaPods, then runs `flutter build ios --simulator --no-codesign`.
6. Updated `.github/workflows/flutter-ci.yml` so the Android and iOS jobs invoke the same verification script. Each job retains its platform artifact upload.
7. Updated historical CI source-contract tests to assert the shared script integration and added six Milestone 208 tests for version pinning, required checks, wrapper bootstrapping, fail-closed platform gates and CI wiring.

## Validation actually run

- `bash -n scripts/verify_flutter.sh`: PASS.
- `bash -n scripts/setup_flutter.sh`: PASS.
- PyYAML parsed `.github/workflows/flutter-ci.yml`; top-level workflow/jobs structure was readable and both `android` and `ios` jobs were present.
- Focused Milestone 208 validation tests: 6 passed.
- Updated historical Flutter CI regression tests: 7 passed.
- Full Python tooling suite with `PYTHONTRACEMALLOC=5` and `-W always::ResourceWarning`: **1,055 passed, 0 failed**; no Python `ResourceWarning` was emitted.
- The Python interpreter emitted a separate spreadsheet-runtime warmup `RemoteError` during startup. It did not stop test execution and is not counted as a test failure.
- `tooling/check_build_environment.py`: exit 1, Flutter/Dart/Android SDK/ADB/Xcode/CocoaPods missing; Java 21 available.
- `tooling/android_build_preflight.py`: exit 1, 11/16 checks passed. Missing Gradle wrapper launcher/JAR, Android SDK, Flutter and ADB.
- `bash scripts/verify_flutter.sh --checks`: exit 10, expected fail-closed result because Flutter and Dart are not on PATH.
- `git ls-remote https://github.com/flutter/flutter.git refs/tags/3.38.5`: exit 128, `Could not resolve host: github.com`. Flutter SDK installation could not proceed because this environment cannot resolve GitHub.
- Flutter/Dart format, analyzer, Dart tests, Android debug APK, iOS simulator build and hosted GitHub Actions run: **not executed**. No local SDK/toolchain was available; no CI run was observed.
- No physical Android/iOS device validation was performed.

## Release decision

**Milestone engineering work completed with platform-validation blockers. This is not a release-ready or production-ready build.** CI now uses a common version-pinned validation script and the missing Android wrapper files can be bootstrapped from the installed Flutter SDK template, but successful hosted CI and platform builds remain unverified. Keep restore canonical replacement and rollback execution safety-gated until the independent durability and device validation requirements are met.

## Next five-milestone plan

After reviewing the permanent goal and Sections 1–3 against the current source inventory and validation gaps, the next active plan is Milestones 209–213:

- 209: Obtain and verify a real hosted Flutter CI run using pinned Flutter 3.38.5; fix any formatter, analyzer, Dart-test or platform compilation errors it exposes.
- 210: Complete the restore compensation platform-durability audit, including native journal durability, canonical database/receipt installation and rollback recovery proofs. Keep destructive operations disabled unless every prerequisite is independently validated.
- 211: Audit and integrate app-wide Gujarati/Hindi/English localization, persisted System/Light/Dark appearance and configurable date-format live preview; prove display changes never rewrite stored UTC timestamps.
- 212: End-to-end reports and exports audit across PDF/CSV/XLSX, with currency-separated totals, date-format handling, ledger/overdue coverage, correct escaping and reconciliation to source records.
- 213: Android Quick Entry widget end-to-end security and lifecycle validation: profile-bound routing, locked-profile behavior, validation, transaction persistence and widget refresh. iOS WidgetKit parity remains a separately scoped decision.

## Known blockers carried forward

- Flutter/Dart 3.38.5 SDK and a network path to install it are unavailable in this environment.
- Android SDK, ADB and Gradle wrapper files are absent from the archived project; the new verification script can generate wrapper files from the pinned Flutter SDK once that SDK is available.
- macOS, Xcode and CocoaPods are unavailable, so iOS simulator compilation cannot be run here.
- No hosted CI workflow run or physical-device testing has been observed.
- Restore compensation remains fail-closed for canonical installation and rollback pending full platform durability and crash/power-loss evidence.
