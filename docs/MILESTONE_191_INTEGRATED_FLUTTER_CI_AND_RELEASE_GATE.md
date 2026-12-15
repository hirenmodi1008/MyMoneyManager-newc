# Milestone 191: Integrated Flutter CI and release gate

## Why this milestone exists

The project has accumulated substantial Flutter source and Python source-contract
coverage, but a Python pass is not evidence that Dart compiles or that Android and
iOS builds succeed. This milestone makes real Flutter verification an explicit,
repeatable gate on hosted runners that provide the required SDKs.

## Changes

- Expanded GitHub Actions into separate Ubuntu Android and macOS iOS jobs.
- Both jobs install the exact Flutter version pinned by `.flutter-version`.
- Both jobs run Flutter/Dart version reporting, `flutter doctor`, dependency
  resolution, Dart formatting, static analysis, and the Flutter unit/widget suite.
- Android job builds a debug APK and uploads it as a workflow artifact.
- iOS job builds a simulator app without code signing and uploads it as an artifact.
- Added workflow permissions, concurrency cancellation, and job timeouts.
- Formatting checks include `integration_test` sources.
- Analyzer uses `--fatal-infos` so informational diagnostics are not silently
  accepted as a clean result.

## Verification performed in this workspace

- Confirmed Flutter and Dart executables are not installed or discoverable on PATH.
- Checked common SDK installation locations; no executable was found.
- DNS lookup for `storage.googleapis.com` failed in this workspace. Therefore the
  pinned SDK could not be downloaded here.
- The GitHub Actions workflow was authored and structurally inspected, but has
  NOT been triggered from this workspace. No hosted CI result is claimed.
- Python source-contract suite results are reported separately in the milestone
  delivery; 922 tests passed in `test/tooling`. They do not replace Dart analysis, Flutter tests, or platform builds.

## Project-wide release status

| Gate | Status | Evidence / limitation |
|---|---|---|
| Flutter source present | Implemented | 329 Dart files in this checkout |
| Dart tests present | Implemented, execution pending | 165 Dart test files |
| Python source-contract suite | Executable locally | Does not compile or execute Flutter |
| Flutter SDK in this workspace | Blocked | Not installed; network DNS unavailable |
| Dart format / analyzer | Not run | Requires Flutter/Dart SDK |
| Flutter unit/widget tests | Not run | Requires Flutter/Dart SDK |
| Android debug APK | Not built locally | Requires Flutter and Android SDK |
| iOS simulator build | Not built locally | Requires Flutter and macOS/Xcode |
| Device testing | Pending | Requires physical devices or hosted device lab |

## Important limits

This milestone does not claim the app is 50%, 90%, or production complete based on
file counts. File counts are inventory only. Hosted CI must actually run and pass
before any Dart/platform verification gate can be marked passed. The iOS job is a
simulator build, not an App Store-signed release. Android output is a debug APK,
not a production release.

## How to run the new verification

Push this repository to GitHub or open a pull request. The workflow runs
automatically on push/PR, or can be started with **Actions → Flutter CI →
Run workflow**. Download the Android APK or iOS simulator artifact from a
successful workflow run.

For a local machine with network access, run:

```bash
./scripts/setup_flutter.sh
./scripts/verify_flutter.sh
```

Android builds additionally require Android SDK setup. iOS builds require macOS
and Xcode. Do not mark these gates complete until the actual commands succeed.

## Additional test discovery note

A separate discovery attempt against the top-level `tools` directory exited before
collecting tests because the hosted Python environment's spreadsheet runtime
warmup failed during interpreter startup. It collected zero tests and is not
counted in the 922 passing `test/tooling` tests.


## Hosted CI execution restriction and current state (2026-12-11)

The repository's permanent bug-register instruction prohibits enabling, manually dispatching, re-running or otherwise using GitHub Actions because of the user's payment/billing constraint. The GitHub workflow file is not permission to trigger Actions. Codemagic is the intended hosted verification provider, but no Codemagic connector/action is currently available through the connected tools in this session.

The workflow and its source-contract test now share the repository's `.flutter-version` pin across all three jobs. This is a source correction only. It does not prove that Python tooling, Dart formatting, Flutter analysis/tests, native host tests, Gradle or APK packaging pass. The next release gate is a Codemagic result and complete logs for the exact current M210 HEAD, not a GitHub Actions run.
