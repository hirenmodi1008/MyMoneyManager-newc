#!/usr/bin/env python3
"""Explicit Android APK install/launch smoke test; never uninstalls app data."""
from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

PACKAGE_ID = "com.hirenmodi1008.mymoneymanager"


def adb_base(adb: str, serial: str | None) -> list[str]:
    return [adb] + (["-s", serial] if serial else [])


def run_smoke_test(apk: Path, serial: str | None = None, install: bool = False,
                   runner=subprocess.run, adb_path: str | None = None) -> int:
    adb = adb_path or shutil.which("adb")
    if not adb:
        print("ERROR: adb not found. Install Android SDK Platform-Tools.")
        return 2
    apk = apk.resolve()
    if not apk.is_file():
        print(f"ERROR: APK does not exist: {apk}")
        return 2

    base = adb_base(adb, serial)
    devices = runner([adb, "devices"], capture_output=True, text=True, check=False)
    if devices.returncode != 0:
        print("ERROR: adb devices failed.")
        return devices.returncode
    connected = [
        line.split("\t", 1)[0] for line in devices.stdout.splitlines()
        if "\tdevice" in line
    ]
    if serial:
        if serial not in connected:
            print(f"ERROR: selected device is not connected/authorized: {serial}")
            return 3
    elif len(connected) != 1:
        print(f"ERROR: expected exactly one authorized device, found {len(connected)}. Use --serial.")
        return 3

    if not install:
        print("DRY RUN: device detected. No APK installed or launched.")
        print("Re-run with --install to install/update and launch the APK.")
        return 0

    commands = [
        base + ["install", "-r", str(apk)],
        base + ["shell", "monkey", "-p", PACKAGE_ID, "-c",
                "android.intent.category.LAUNCHER", "1"],
        base + ["shell", "pm", "path", PACKAGE_ID],
    ]
    for command in commands:
        print("RUN:", " ".join(command))
        result = runner(command, capture_output=True, text=True, check=False)
        output = (result.stdout or "") + (result.stderr or "")
        if output.strip():
            print(output.strip())
        if result.returncode != 0:
            print(f"FAIL: command exited with {result.returncode}.")
            return result.returncode
    print("PASS: APK installed/updated, launcher command accepted, package path returned.")
    print("Manual follow-up still required: unlock, data entry, permission prompts, and notification delivery.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path, help="Path to the built APK")
    parser.add_argument("--serial", help="ADB device serial when multiple devices are connected")
    parser.add_argument("--install", action="store_true",
                        help="Actually install/update and launch. App data is not uninstalled.")
    args = parser.parse_args()
    return run_smoke_test(args.apk, args.serial, args.install)


if __name__ == "__main__":
    raise SystemExit(main())
