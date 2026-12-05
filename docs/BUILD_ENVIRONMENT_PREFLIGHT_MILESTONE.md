# Build Environment Preflight Milestone

## Added
- Read-only `tooling/check_build_environment.py`.
- Detects Flutter, Dart, Java, Android SDK environment path, adb, Xcode command-line tools, and CocoaPods.
- Supports human-readable and JSON output.
- Includes separate Android and iOS prerequisite summaries.
- Tests cover missing toolchains, invalid Android SDK paths, and truthful readiness reporting.

## Run
From the project root:

```bash
python3 tooling/check_build_environment.py
python3 tooling/check_build_environment.py --json
python3 tooling/native_scaffold_audit.py
```

## Current environment note
This environment does not have Flutter, Dart, adb, Xcode, or CocoaPods available. Java is installed, but Android SDK environment variables are not configured. Consequently, neither native platform can be built or device-tested here.

The preflight is diagnostic only. It does not install SDKs, create native projects, or claim that notifications work.
