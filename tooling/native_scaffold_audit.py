#!/usr/bin/env python3
"""Read-only audit for Flutter Android/iOS native scaffold completeness.

This tool intentionally does not generate, overwrite, or mutate native project
files. Run it from the repository root:
  python3 tooling/native_scaffold_audit.py
  python3 tooling/native_scaffold_audit.py --json
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Iterable

APP_ID = "com.hirenmodi1008.mymoneymanager"
REQUIRED_FILES = {
    "android": (
        "android/settings.gradle.kts",
        "android/build.gradle.kts",
        "android/app/build.gradle.kts",
        "android/app/src/main/AndroidManifest.xml",
        "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt",
        "android/gradle/wrapper/gradle-wrapper.properties",
        "android/gradle/wrapper/gradle-wrapper.jar",
        "android/gradlew",
        "android/gradlew.bat",
    ),
    "ios": (
        "ios/Podfile",
        "ios/Runner.xcodeproj/project.pbxproj",
        "ios/Runner.xcworkspace/contents.xcworkspacedata",
        "ios/Flutter/AppFrameworkInfo.plist",
        "ios/Runner/AppDelegate.swift",
        "ios/Runner/Info.plist",
        "ios/Runner/Base.lproj/LaunchScreen.storyboard",
        "ios/Runner/Base.lproj/Main.storyboard",
        "ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json",
    ),
}


def _read(root: Path, relative: str) -> str:
    try:
        return (root / relative).read_text(encoding="utf-8")
    except (OSError, UnicodeError):
        return ""


def audit(root: Path) -> dict:
    root = root.resolve()
    missing = {
        platform: [item for item in paths if not (root / item).is_file()]
        for platform, paths in REQUIRED_FILES.items()
    }
    checks: list[dict[str, object]] = []

    def add(name: str, passed: bool, detail: str) -> None:
        checks.append({"name": name, "passed": bool(passed), "detail": detail})

    pubspec = _read(root, "pubspec.yaml")
    android_gradle = _read(root, "android/app/build.gradle.kts")
    manifest = _read(root, "android/app/src/main/AndroidManifest.xml")
    app_delegate = _read(root, "ios/Runner/AppDelegate.swift")
    plist = _read(root, "ios/Runner/Info.plist")
    pbxproj = _read(root, "ios/Runner.xcodeproj/project.pbxproj")

    add("pubspec declares Flutter local notifications", "flutter_local_notifications:" in pubspec,
        "flutter_local_notifications dependency declaration")
    add("Android namespace matches development ID", f'namespace = "{APP_ID}"' in android_gradle,
        APP_ID)
    add("Android application ID matches development ID", f'applicationId = "{APP_ID}"' in android_gradle,
        APP_ID)
    add("Android notification permission declared", "android.permission.POST_NOTIFICATIONS" in manifest,
        "POST_NOTIFICATIONS")
    add("Android reboot permission declared", "android.permission.RECEIVE_BOOT_COMPLETED" in manifest,
        "RECEIVE_BOOT_COMPLETED")
    add("Android scheduled notification receiver declared",
        "ScheduledNotificationReceiver" in manifest, "flutter_local_notifications receiver")
    add("Android boot receiver declared",
        "ScheduledNotificationBootReceiver" in manifest, "boot rescheduling receiver")
    add("iOS notification delegate configured",
        "UNUserNotificationCenter.current().delegate = self" in app_delegate,
        "UNUserNotificationCenter delegate")
    add("iOS Flutter plugins registered", "GeneratedPluginRegistrant.register(with: self)" in app_delegate,
        "GeneratedPluginRegistrant")
    add("iOS display name configured", "My Money Manager" in plist,
        "CFBundleDisplayName")

    bundle_ids = sorted(set(re.findall(r"PRODUCT_BUNDLE_IDENTIFIER\s*=\s*([^;]+);", pbxproj)))
    add("iOS Xcode project contains selected bundle ID", APP_ID in bundle_ids,
        ", ".join(bundle_ids) if bundle_ids else "Xcode project not present or bundle ID not found")

    missing_total = sum(len(items) for items in missing.values())
    failed_checks = sum(1 for item in checks if not item["passed"])
    return {
        "application_id": APP_ID,
        "root": str(root),
        "missing_files": missing,
        "missing_file_count": missing_total,
        "checks": checks,
        "check_count": len(checks),
        "failed_check_count": failed_checks,
        "ready_for_android_build": not missing["android"] and all(
            item["passed"] for item in checks if str(item["name"]).startswith(("Android", "pubspec"))
        ),
        "ready_for_ios_build": not missing["ios"] and all(
            item["passed"] for item in checks if str(item["name"]).startswith("iOS")
        ),
    }


def render_text(result: dict) -> str:
    lines = ["My Money Manager native scaffold audit", f"Development ID: {result['application_id']}", ""]
    for platform in ("android", "ios"):
        missing = result["missing_files"][platform]
        lines.append(f"{platform.upper()}: {'COMPLETE' if not missing else 'INCOMPLETE'}")
        lines.extend(f"  MISSING: {item}" for item in missing)
    lines.append("")
    lines.append(f"Static configuration checks: {result['check_count'] - result['failed_check_count']}/{result['check_count']} PASS")
    for item in result["checks"]:
        lines.append(f"  {'PASS' if item['passed'] else 'FAIL'}: {item['name']} ({item['detail']})")
    lines.append("")
    lines.append(f"Android build readiness: {'READY' if result['ready_for_android_build'] else 'NOT READY'}")
    lines.append(f"iOS build readiness: {'READY' if result['ready_for_ios_build'] else 'NOT READY'}")
    lines.append("This is a read-only file/configuration audit, not a compiler or device test.")
    return "\n".join(lines)


def main(argv: Iterable[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path.cwd(), help="Flutter project root")
    parser.add_argument("--json", action="store_true", help="print machine-readable JSON")
    args = parser.parse_args(argv)
    result = audit(args.root)
    print(json.dumps(result, indent=2) if args.json else render_text(result))
    return 0 if result["missing_file_count"] == 0 and result["failed_check_count"] == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
