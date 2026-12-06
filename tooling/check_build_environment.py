#!/usr/bin/env python3
"""Read-only local build environment check for My Money Manager."""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
from pathlib import Path


def command_version(command: str, args: list[str]) -> str | None:
    executable = shutil.which(command)
    if not executable:
        return None
    try:
        result = subprocess.run(
            [executable, *args], capture_output=True, text=True, timeout=8, check=False
        )
    except (OSError, subprocess.SubprocessError):
        return "installed; version query failed"
    output = (result.stdout + "\n" + result.stderr).strip()
    return output.splitlines()[0] if output else f"installed (exit {result.returncode})"


def inspect_environment() -> dict:
    flutter = command_version("flutter", ["--version", "--machine"])
    dart = command_version("dart", ["--version"])
    java = command_version("java", ["-version"])
    adb = command_version("adb", ["version"])
    xcode = command_version("xcodebuild", ["-version"])
    pods = command_version("pod", ["--version"])

    android_sdk = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    android_sdk_exists = bool(android_sdk and Path(android_sdk).is_dir())

    return {
        "flutter": {"available": flutter is not None, "version": flutter},
        "dart": {"available": dart is not None, "version": dart},
        "java": {"available": java is not None, "version": java},
        "android_sdk": {
            "available": android_sdk_exists,
            "path_configured": bool(android_sdk),
            "path_exists": android_sdk_exists,
        },
        "adb": {"available": adb is not None, "version": adb},
        "xcodebuild": {"available": xcode is not None, "version": xcode},
        "cocoapods": {"available": pods is not None, "version": pods},
        "platform_guidance": {
            "android": "Flutter + Java + Android SDK/adb are required for Android build and device testing.",
            "ios": "macOS + Flutter + Xcode + CocoaPods are required for iOS build and simulator/device testing.",
        },
    }


def render(result: dict) -> str:
    labels = [
        ("flutter", "Flutter SDK"),
        ("dart", "Dart SDK"),
        ("java", "Java"),
        ("android_sdk", "Android SDK"),
        ("adb", "Android Debug Bridge"),
        ("xcodebuild", "Xcode command-line tools"),
        ("cocoapods", "CocoaPods"),
    ]
    lines = ["My Money Manager build environment check", ""]
    for key, label in labels:
        item = result[key]
        state = "AVAILABLE" if item["available"] else "MISSING"
        lines.append(f"{label}: {state}")
        if item.get("version"):
            lines.append(f"  {item['version']}")
        if key == "android_sdk" and item.get("path_configured"):
            lines.append(f"  Configured path exists: {item['path_exists']}")
    lines.extend([
        "",
        "Android: " + (
            "toolchain prerequisites detected" if all(
                result[key]["available"] for key in ("flutter", "java", "android_sdk", "adb")
            ) else "NOT READY"
        ),
        "iOS: " + (
            "toolchain prerequisites detected" if all(
                result[key]["available"] for key in ("flutter", "xcodebuild", "cocoapods")
            ) else "NOT READY"
        ),
        "",
        "This checks tool availability only. It does not compile the app or verify device notifications.",
    ])
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true", help="print JSON")
    args = parser.parse_args()
    result = inspect_environment()
    print(json.dumps(result, indent=2) if args.json else render(result))
    android_ready = all(result[key]["available"] for key in ("flutter", "java", "android_sdk", "adb"))
    ios_ready = all(result[key]["available"] for key in ("flutter", "xcodebuild", "cocoapods"))
    return 0 if android_ready or ios_ready else 1


if __name__ == "__main__":
    raise SystemExit(main())
