#!/usr/bin/env bash
# Run from the Flutter project root after installing Flutter + Android SDK.
# This script stops on the first failed command and does not install SDKs.
set -euo pipefail

if ! command -v flutter >/dev/null 2>&1; then
  echo "ERROR: Flutter SDK is not on PATH." >&2
  exit 2
fi

python3 tooling/android_build_preflight.py
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter build apk --debug

echo "Android debug APK build completed. Install and test notifications on a physical device separately."
