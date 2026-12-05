#!/usr/bin/env python3
"""Read-only preflight for the Android restore filesystem JNI build.

This script does not compile code and does not change project files.
"""
from __future__ import annotations

import os
import pathlib
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
ANDROID = ROOT / "android"
APP_GRADLE = ANDROID / "app" / "build.gradle.kts"
CMAKE = ANDROID / "app" / "src" / "main" / "cpp" / "CMakeLists.txt"
CPP = ANDROID / "app" / "src" / "main" / "cpp" / "restore_fs_inspector.cpp"
KOTLIN = next((ANDROID / "app" / "src" / "main" / "kotlin").rglob("MainActivity.kt"))
LOCAL_PROPERTIES = ANDROID / "local.properties"


def main() -> int:
    checks: list[tuple[str, bool, str]] = []
    sdk = os.environ.get("ANDROID_SDK_ROOT") or os.environ.get("ANDROID_HOME")
    checks.append(("Android SDK environment", bool(sdk), sdk or "ANDROID_SDK_ROOT/ANDROID_HOME unset"))
    checks.append(("Flutter executable", shutil.which("flutter") is not None,
                   shutil.which("flutter") or "flutter not found in PATH"))
    checks.append(("Gradle executable", shutil.which("gradle") is not None,
                   shutil.which("gradle") or "gradle not found in PATH"))
    checks.append(("CMake executable", shutil.which("cmake") is not None,
                   shutil.which("cmake") or "cmake not found in PATH"))
    checks.append(("NDK environment", bool(os.environ.get("ANDROID_NDK_HOME") or
                                           os.environ.get("ANDROID_NDK_ROOT")),
                   "NDK env var set" if (os.environ.get("ANDROID_NDK_HOME") or
                                         os.environ.get("ANDROID_NDK_ROOT")) else
                   "NDK path not explicitly supplied; Gradle may resolve ndkVersion from SDK"))
    checks.append(("Flutter local.properties", LOCAL_PROPERTIES.is_file(),
                   str(LOCAL_PROPERTIES) if LOCAL_PROPERTIES.is_file() else "not present"))
    checks.append(("App Gradle CMake wiring", APP_GRADLE.is_file() and
                   "externalNativeBuild" in APP_GRADLE.read_text() and
                   "CMakeLists.txt" in APP_GRADLE.read_text(), str(APP_GRADLE)))
    checks.append(("CMake project", CMAKE.is_file() and
                   "restore_fs_inspector.cpp" in CMAKE.read_text(), str(CMAKE)))
    checks.append(("JNI C++ source", CPP.is_file() and "openat(" in CPP.read_text() and
                   "fstatat(" in CPP.read_text(), str(CPP)))
    checks.append(("Kotlin JNI declaration", KOTLIN.is_file() and
                   "nativeInspectStagingChild" in KOTLIN.read_text(), str(KOTLIN)))

    failed = 0
    for name, ok, detail in checks:
        print(f'{"PASS" if ok else "BLOCKED"} | {name} | {detail}')
        if not ok:
            failed += 1
    print(f"\n{len(checks) - failed}/{len(checks)} preflight checks satisfied.")
    print("This is an environment/source preflight only. It is not a build or runtime test.")
    return 0 if failed == 0 else 2


if __name__ == "__main__":
    raise SystemExit(main())
