#!/usr/bin/env bash
set -euo pipefail

PACKAGE="com.hirenmodi1008.mymoneymanager"
ADB="${ADB:-adb}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="${1:-${TMPDIR:-/tmp}/mmm-notification-device-qa-${STAMP}}"
mkdir -p "$OUT"

if ! command -v "$ADB" >/dev/null 2>&1; then
  echo "ERROR: adb not found. Install Android platform-tools and set ADB if needed." >&2
  exit 2
fi
if ! "$ADB" get-state >/dev/null 2>&1; then
  echo "ERROR: No authorized Android device/emulator. Connect and authorize USB debugging." >&2
  exit 3
fi

capture() {
  local name="$1"
  shift
  {
    echo "COMMAND: $*"
    "$@" 2>&1 || echo "[command returned non-zero; see output above]"
  } > "$OUT/$name.txt"
}

{
  echo "My Money Manager notification device QA"
  echo "UTC capture: $STAMP"
  echo "Package: $PACKAGE"
  echo "Device serial: $("$ADB" get-serialno 2>/dev/null || true)"
  echo
  echo "This script is read-only. It does not grant/revoke permissions, clear data,"
  echo "change alarms, force-stop the app, or reboot the device."
} > "$OUT/README.txt"

capture device.txt "$ADB" shell getprop
capture package.txt "$ADB" shell dumpsys package "$PACKAGE"
capture notification.txt "$ADB" shell dumpsys notification
capture alarms.txt "$ADB" shell dumpsys alarm
capture appops.txt "$ADB" shell cmd appops get "$PACKAGE" POST_NOTIFICATION
capture device_idle.txt "$ADB" shell dumpsys deviceidle
capture timezone.txt "$ADB" shell getprop persist.sys.timezone
capture app_processes.txt "$ADB" shell pidof "$PACKAGE"

{
  echo "Artifacts saved to: $OUT"
  echo
  echo "Quick review hints:"
  echo "- package.txt: installed version, requested/granted permissions and receivers"
  echo "- appops.txt: notification app-op state (availability varies by Android version)"
  echo "- notification.txt: notification service state and channel settings"
  echo "- alarms.txt: scheduled alarm entries (system output can be large)"
  echo "- device_idle.txt: Doze/device-idle state"
  echo "- timezone.txt: device timezone property"
  echo "- app_processes.txt: empty output may mean the app process is not running"
  echo
  echo "Do not share raw dumps publicly without reviewing them for device-specific data."
} >> "$OUT/README.txt"

echo "QA evidence captured in: $OUT"
