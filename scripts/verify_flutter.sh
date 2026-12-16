#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TARGET="${1:---checks}"
case "$TARGET" in
  --checks|--android|--ios|--all) ;;
  *)
    echo "Usage: $0 [--checks|--android|--ios|--all]" >&2
    exit 2
    ;;
esac

if ! command -v flutter >/dev/null 2>&1 || ! command -v dart >/dev/null 2>&1; then
  echo "Flutter and Dart must be on PATH. Run ./scripts/setup_flutter.sh first." >&2
  exit 10
fi

EXPECTED_VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/.flutter-version")"
ACTUAL_VERSION="$(flutter --version --machine | python3 -c 'import json,sys; print(json.load(sys.stdin)["frameworkVersion"])')"
if [ "$ACTUAL_VERSION" != "$EXPECTED_VERSION" ]; then
  echo "Flutter version mismatch: expected $EXPECTED_VERSION, found $ACTUAL_VERSION." >&2
  exit 11
fi

flutter --version
dart --version

# Collect every independent diagnostic result before deciding whether the
# platform build is allowed. A formatting/analyzer failure must not hide
# failures in the remaining test suites.
CI_CHECK_FAILURES=0
source "$ROOT_DIR/scripts/ci_check_runner.sh"

ci_run_check "CI check aggregator failure-injection regression" bash "$ROOT_DIR/tools/ci_tests/test_check_aggregator.sh"
ci_run_check "Native host runner failure-aggregation regression" bash "$ROOT_DIR/tools/ci_tests/test_native_host_runner_aggregates_failures.sh"
ci_run_check "Swift host runner failure-aggregation regression" bash "$ROOT_DIR/tools/ci_tests/test_swift_host_runner_aggregates_failures.sh"
ci_run_check "Shell syntax for every CI script and test harness" bash -c '
  for file in "$@"; do
    bash -n "$file" || exit $?
  done
' _ \
  "$ROOT_DIR/scripts/verify_flutter.sh" \
  "$ROOT_DIR/scripts/ci_check_runner.sh" \
  "$ROOT_DIR/tools/ci_tests/test_check_aggregator.sh" \
  "$ROOT_DIR/tools/ci_tests/test_native_host_runner_aggregates_failures.sh" \
  "$ROOT_DIR/tools/ci_tests/test_swift_host_runner_aggregates_failures.sh" \
  "$ROOT_DIR/tools/native_inspector_host_tests/run_host_tests.sh" \
  "$ROOT_DIR/tools/ios_journal_host_tests/run_host_tests.sh"

if [ -f "$ROOT_DIR/tools/native_inspector_host_tests/run_host_tests.sh" ]; then
  ci_run_check "Native restore filesystem inspector host tests" bash "$ROOT_DIR/tools/native_inspector_host_tests/run_host_tests.sh"
fi

ci_run_check "All Python tooling regression and source-contract tests" python3 -m unittest discover -s test/tooling -p 'test_*.py'
ci_run_check "All native/tooling Python contract tests" python3 -m unittest discover -s tools -p 'test_*.py'

if command -v swiftc >/dev/null 2>&1; then
  ci_run_check "Portable Swift production journal coordinator fault-injection tests" bash "$ROOT_DIR/tools/ios_journal_host_tests/run_host_tests.sh"
elif [ "$(uname -s)" = "Darwin" ]; then
  echo "Swift compiler is required for iOS journal fault-injection host tests." >&2
  CI_CHECK_FAILURES=1
else
  echo "Swift compiler unavailable; skipping portable Swift host tests on this non-Apple host."
fi

# Dependency resolution is a prerequisite for Dart/Flutter checks.
flutter pub get

FORMAT_PATHS=(lib test)
if [ -d integration_test ]; then
  FORMAT_PATHS+=(integration_test)
fi
ci_run_check "Dart formatting across all production and test sources" dart format --output=none --set-exit-if-changed "${FORMAT_PATHS[@]}"
ci_run_check "Flutter analyzer across the complete project" flutter analyze --fatal-infos
ci_run_check "Complete Flutter unit and widget test suite" flutter test --reporter expanded

if [ "$CI_CHECK_FAILURES" -ne 0 ]; then
  echo "VERIFICATION FAILED: one or more independent checks failed. All eligible checks above were attempted; platform builds are blocked until the failures are fixed and the full check set passes." >&2
  exit 40
fi

echo "ALL PRE-BUILD CHECKS PASSED. Platform build may proceed."

ensure_android_wrapper() {
  local wrapper="$ROOT_DIR/android/gradlew"
  local wrapper_jar="$ROOT_DIR/android/gradle/wrapper/gradle-wrapper.jar"
  local wrapper_properties="$ROOT_DIR/android/gradle/wrapper/gradle-wrapper.properties"
  if [ -x "$wrapper" ] && [ -f "$wrapper_jar" ] && [ -f "$wrapper_properties" ]; then
    return
  fi

  echo "Android Gradle wrapper files are missing; generating canonical wrapper files from the pinned Flutter SDK template."
  local temp_dir
  temp_dir="$(mktemp -d)"
  trap 'rm -rf "$temp_dir"' RETURN
  flutter create --platforms=android --project-name mmm_wrapper "$temp_dir/wrapper_project"
  mkdir -p "$ROOT_DIR/android/gradle/wrapper"
  cp "$temp_dir/wrapper_project/android/gradlew" "$wrapper"
  cp "$temp_dir/wrapper_project/android/gradle/wrapper/gradle-wrapper.jar" "$wrapper_jar"
  cp "$temp_dir/wrapper_project/android/gradle/wrapper/gradle-wrapper.properties" "$wrapper_properties"
  if [ -f "$temp_dir/wrapper_project/android/gradlew.bat" ]; then
    cp "$temp_dir/wrapper_project/android/gradlew.bat" "$ROOT_DIR/android/gradlew.bat"
  fi
  chmod +x "$wrapper"
  rm -rf "$temp_dir"
  trap - RETURN
}

build_android() {
  local sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
  if [ -z "$sdk" ] || [ ! -d "$sdk" ]; then
    echo "Android build requested but ANDROID_SDK_ROOT/ANDROID_HOME is not configured to an existing SDK directory." >&2
    exit 20
  fi
  if ! command -v java >/dev/null 2>&1; then
    echo "Android build requested but Java is missing from PATH." >&2
    exit 21
  fi
  ensure_android_wrapper

  echo "Running read-only Android SDK, application identity, manifest and wrapper preflight."
  python3 "$ROOT_DIR/tooling/android_build_preflight.py" --root "$ROOT_DIR"

  echo "Running Android production-coordinator JVM fault-injection unit tests."
  (cd "$ROOT_DIR/android" && ./gradlew :app:testDebugUnitTest --no-daemon)
  flutter build apk --debug
}

build_ios() {
  if [ "$(uname -s)" != "Darwin" ] || ! command -v xcodebuild >/dev/null 2>&1; then
    echo "iOS simulator build requires macOS and Xcode command-line tools." >&2
    exit 30
  fi
  if ! command -v pod >/dev/null 2>&1; then
    echo "iOS simulator build requires CocoaPods." >&2
    exit 31
  fi
  if [ ! -f "$ROOT_DIR/ios/Runner.xcodeproj/project.pbxproj" ]; then
    echo "iOS Xcode project is missing; generating the standard iOS platform scaffold while preserving the tracked CocoaPods configuration."
    # Preserve the tracked Podfile and existing native Runner/Flutter files.
    # In particular, AppDelegate.swift contains custom Darwin restore adapters;
    # replacing it with a generated Flutter template would silently remove them.
    scaffold_backup="$(mktemp -d)"
    if [ ! -f "$ROOT_DIR/ios/Podfile" ]; then
      rm -rf "$scaffold_backup"
      echo "Tracked ios/Podfile is required to preserve the supported deployment target." >&2
      exit 34
    fi
    cp "$ROOT_DIR/ios/Podfile" "$scaffold_backup/Podfile"
    if [ -d "$ROOT_DIR/ios/Runner" ]; then
      cp -R "$ROOT_DIR/ios/Runner" "$scaffold_backup/Runner"
    fi
    if [ -f "$ROOT_DIR/ios/Flutter/AppFrameworkInfo.plist" ]; then
      mkdir -p "$scaffold_backup/Flutter"
      cp "$ROOT_DIR/ios/Flutter/AppFrameworkInfo.plist" "$scaffold_backup/Flutter/AppFrameworkInfo.plist"
    fi

    restore_ios_scaffold_inputs() {
      cp "$scaffold_backup/Podfile" "$ROOT_DIR/ios/Podfile"
      if [ -d "$scaffold_backup/Runner" ]; then
        mkdir -p "$ROOT_DIR/ios/Runner"
        cp -R "$scaffold_backup/Runner/." "$ROOT_DIR/ios/Runner/"
      fi
      if [ -f "$scaffold_backup/Flutter/AppFrameworkInfo.plist" ]; then
        mkdir -p "$ROOT_DIR/ios/Flutter"
        cp "$scaffold_backup/Flutter/AppFrameworkInfo.plist" "$ROOT_DIR/ios/Flutter/AppFrameworkInfo.plist"
      fi
    }

    if ! flutter create --platforms=ios --project-name my_money_manager --org com.hirenmodi1008 "$ROOT_DIR"; then
      restore_ios_scaffold_inputs
      rm -rf "$scaffold_backup"
      echo "Flutter iOS scaffold generation failed; tracked iOS files were restored." >&2
      exit 32
    fi
    restore_ios_scaffold_inputs
    rm -rf "$scaffold_backup"
  fi
  if [ ! -f "$ROOT_DIR/ios/Runner.xcodeproj/project.pbxproj" ]; then
    echo "Flutter did not generate ios/Runner.xcodeproj/project.pbxproj." >&2
    exit 32
  fi

  if ! grep -qE "^platform :ios, ['\"]15\\.0['\"]" "$ROOT_DIR/ios/Podfile"; then
    echo "Restored ios/Podfile does not declare the required iOS 15.0 platform." >&2
    exit 35
  fi

  # Xcode 27.2 supports iOS Simulator deployment targets from iOS 15.0.
  # Flutter's generated project template may still default the Runner target
  # to 13.0, so align the generated project with the tracked Podfile.
  python3 - "$ROOT_DIR/ios/Runner.xcodeproj/project.pbxproj" <<'PY'
import pathlib
import re
import sys

project = pathlib.Path(sys.argv[1])
source = project.read_text(encoding="utf-8")
updated, count = re.subn(
    r"(IPHONEOS_DEPLOYMENT_TARGET = )13\.0(;)",
    r"\g<1>15.0\g<2>",
    source,
)
if count == 0 and "IPHONEOS_DEPLOYMENT_TARGET = 15.0;" not in updated:
    raise SystemExit("Could not locate the generated iOS deployment target setting.")
project.write_text(updated, encoding="utf-8")
print(f"Aligned {count} generated Xcode deployment target setting(s) to iOS 15.0.")
PY

  if grep -q "IPHONEOS_DEPLOYMENT_TARGET = 13.0;" "$ROOT_DIR/ios/Runner.xcodeproj/project.pbxproj"; then
    echo "Generated Runner project still contains an unsupported iOS 13.0 deployment target." >&2
    exit 33
  fi

  flutter build ios --simulator --no-codesign --verbose
}

case "$TARGET" in
  --android) build_android ;;
  --ios) build_ios ;;
  --all) build_android; build_ios ;;
  --checks) echo "Flutter checks passed. No platform build was requested." ;;
esac
