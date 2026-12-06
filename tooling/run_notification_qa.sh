#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

APK=""
INSTALL=0
SERIAL=""

usage() {
  echo "Usage: bash tooling/run_notification_qa.sh [--apk PATH] [--install] [--serial DEVICE_SERIAL]"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --apk)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      APK="$2"; shift 2 ;;
    --install)
      INSTALL=1; shift ;;
    --serial)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      SERIAL="$2"; shift 2 ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      echo "Unknown argument: $1"; usage; exit 2 ;;
  esac
done

if [[ "$INSTALL" -eq 1 && -z "$APK" ]]; then
  echo "ERROR: --install requires --apk PATH."
  exit 2
fi

command -v flutter >/dev/null 2>&1 || {
  echo "ERROR: Flutter SDK not found on PATH."
  exit 2
}

echo "== Notification unit/source tests =="
flutter test test/features/finance/notifications
flutter test test/features/finance/presentation/recurring_notification_preferences_source_test.dart

echo "== Flutter static analysis =="
flutter analyze

if [[ -n "$APK" ]]; then
  DEVICE_ARGS=("$APK")
  if [[ "$INSTALL" -eq 1 ]]; then DEVICE_ARGS+=("--install"); fi
  if [[ -n "$SERIAL" ]]; then DEVICE_ARGS+=("--serial" "$SERIAL"); fi
  echo "== Android device smoke test =="
  python3 tooling/android_device_smoke_test.py "${DEVICE_ARGS[@]}"
fi

echo "Notification QA command sequence completed."
echo "Reminder: scheduled delivery, reboot, permission denial, and battery restrictions still require manual physical-device verification."
