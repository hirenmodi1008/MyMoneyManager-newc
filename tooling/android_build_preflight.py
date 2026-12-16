#!/usr/bin/env python3
"""Read-only Android build and notification configuration preflight."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess


APP_ID = "com.hirenmodi1008.mymoneymanager"


def read(root: Path, relative: str) -> str:
    try:
        return (root / relative).read_text(encoding="utf-8")
    except (OSError, UnicodeError):
        return ""


def command_available(name: str) -> bool:
    return shutil.which(name) is not None


def flutter_ndk_version() -> str | None:
    """Read the NDK version from the Flutter SDK actually selected on PATH."""
    executable = shutil.which("flutter")
    if not executable:
        return None
    sdk_root = Path(executable).resolve().parent.parent
    extension = sdk_root / "packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt"
    try:
        source = extension.read_text(encoding="utf-8")
    except (OSError, UnicodeError):
        return None
    match = re.search(r'val\\s+ndkVersion\\s*:\\s*String\\s*=\\s*"([0-9.]+)"', source)
    return match.group(1) if match else None


def inspect(root: Path) -> dict:
    root = root.resolve()
    gradle_app = read(root, "android/app/build.gradle.kts")
    gradle_settings = read(root, "android/settings.gradle.kts")
    wrapper_props = read(root, "android/gradle/wrapper/gradle-wrapper.properties")
    manifest = read(root, "android/app/src/main/AndroidManifest.xml")
    local_properties = read(root, "android/local.properties")
    main_activity = read(
        root,
        "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt",
    )

    sdk_path = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    if not sdk_path:
        match = re.search(r"(?m)^sdk\.dir=(.+)$", local_properties)
        sdk_path = match.group(1).strip() if match else None
    sdk_root = Path(sdk_path).expanduser() if sdk_path else None
    sdk_exists = bool(sdk_root and sdk_root.is_dir())
    compile_platform_exists = bool(sdk_root and (sdk_root / "platforms/android-36").is_dir())
    cmake_exists = bool(sdk_root and (sdk_root / "cmake/3.22.1").is_dir())
    expected_ndk = flutter_ndk_version()
    ndk_root = sdk_root / "ndk" if sdk_root else None
    exact_ndk_exists = bool(
        expected_ndk and ndk_root and (ndk_root / expected_ndk).is_dir()
    )
    if not exact_ndk_exists and expected_ndk and sdk_root:
        legacy_ndk = sdk_root / "ndk-bundle" / "source.properties"
        try:
            legacy_metadata = legacy_ndk.read_text(encoding="utf-8")
        except (OSError, UnicodeError):
            legacy_metadata = ""
        revision = re.search(r"(?m)^Pkg.Revision\\s*=\\s*(.+)$", legacy_metadata)
        exact_ndk_exists = bool(revision and revision.group(1).strip() == expected_ndk)

    checks = []

    def add(name: str, passed: bool, detail: str) -> None:
        checks.append({"name": name, "passed": bool(passed), "detail": detail})

    add("Android application namespace", f'namespace = "{APP_ID}"' in gradle_app, APP_ID)
    add("Android application ID", f'applicationId = "{APP_ID}"' in gradle_app, APP_ID)
    add("Android Gradle Kotlin DSL settings", bool(gradle_settings.strip()), "settings.gradle.kts")
    add("Gradle wrapper distribution configured",
        "distributionUrl=https\\://services.gradle.org/distributions/gradle-" in wrapper_props,
        "Gradle distribution URL")
    add("Gradle wrapper executable present", (root / "android/gradlew").is_file(), "android/gradlew")
    add("Gradle wrapper JAR present",
        (root / "android/gradle/wrapper/gradle-wrapper.jar").is_file(),
        "gradle-wrapper.jar")
    add("Android MainActivity package",
        f"package {APP_ID}" in main_activity, "Kotlin package declaration")
    add("POST_NOTIFICATIONS permission",
        "android.permission.POST_NOTIFICATIONS" in manifest, "Android 13+ runtime permission")
    add("RECEIVE_BOOT_COMPLETED permission",
        "android.permission.RECEIVE_BOOT_COMPLETED" in manifest, "reboot rescheduling")
    add("Scheduled notification receiver",
        "ScheduledNotificationReceiver" in manifest, "plugin receiver")
    add("Boot rescheduling receiver",
        "ScheduledNotificationBootReceiver" in manifest, "plugin boot receiver")
    add("Core library desugaring enabled",
        "isCoreLibraryDesugaringEnabled = true" in gradle_app
        and "desugar_jdk_libs" in gradle_app, "notification plugin Java API compatibility")
    add("Android SDK path available", sdk_exists,
        str(sdk_path) if sdk_path else "ANDROID_HOME/ANDROID_SDK_ROOT/local.properties sdk.dir not configured")
    add("Android compile SDK 36 installed", compile_platform_exists, "platforms/android-36")
    add("Android CMake 3.22.1 installed", cmake_exists, "cmake/3.22.1")
    add("Flutter NDK version resolved", expected_ndk is not None,
        expected_ndk or "could not read ndkVersion from selected Flutter SDK")
    add("Flutter-required Android NDK installed", exact_ndk_exists,
        f"ndk/{expected_ndk}" if expected_ndk else "expected version unavailable")
    add("Flutter CLI available", command_available("flutter"), "flutter on PATH")
    add("Java CLI available", command_available("java"), "java on PATH")
    add("ADB available", command_available("adb"), "adb on PATH")

    passed = sum(1 for item in checks if item["passed"])
    return {
        "application_id": APP_ID,
        "check_count": len(checks),
        "passed_count": passed,
        "failed_count": len(checks) - passed,
        "checks": checks,
        "ready_for_android_build": all(item["passed"] for item in checks),
    }


def render(result: dict) -> str:
    lines = [
        "My Money Manager Android build preflight",
        f"Development ID: {result['application_id']}",
        f"Configuration/environment checks: {result['passed_count']}/{result['check_count']} PASS",
    ]
    for item in result["checks"]:
        lines.append(f"  {'PASS' if item['passed'] else 'FAIL'}: {item['name']} ({item['detail']})")
    lines.append("")
    lines.append(
        "Android build preflight: READY" if result["ready_for_android_build"]
        else "Android build preflight: NOT READY"
    )
    lines.append("This is a read-only preflight, not a Gradle build or device notification test.")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    result = inspect(args.root)
    print(json.dumps(result, indent=2) if args.json else render(result))
    return 0 if result["ready_for_android_build"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
