#!/usr/bin/env python3
"""Bootstrap local Flutter development safely; no SDK installation or licenses."""
from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path


def build_commands(project_root: Path, build: bool = False) -> list[list[str]]:
    python = sys.executable
    commands = [
        [python, "tooling/generate_native_scaffolding.py", "--apply"],
        ["flutter", "pub", "get"],
    ]
    if build:
        commands.append(["flutter", "build", "apk", "--debug"])
    return commands


def run_bootstrap(project_root: Path, apply: bool = False,
                  build: bool = False, runner=subprocess.run) -> int:
    project_root = project_root.resolve()
    flutter = shutil.which("flutter")
    if not flutter:
        print("ERROR: Flutter SDK not found on PATH. Install Flutter and reopen the terminal.")
        return 2

    commands = build_commands(project_root, build)
    if not apply:
        print("DRY RUN: no commands executed.")
        for command in commands:
            print("  " + " ".join(command))
        print("Review the commands, then rerun with --apply.")
        return 0

    for command in commands:
        print("RUN:", " ".join(command))
        result = runner(command, cwd=project_root, check=False)
        if result.returncode != 0:
            print(f"STOP: command failed with exit code {result.returncode}.")
            return result.returncode
    print("Bootstrap commands completed. This does not prove device or release readiness.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true",
                        help="Generate missing native scaffolding and fetch Dart dependencies.")
    parser.add_argument("--build", action="store_true",
                        help="Also build a debug APK; requires --apply.")
    args = parser.parse_args()
    if args.build and not args.apply:
        parser.error("--build requires --apply.")
    return run_bootstrap(Path(__file__).resolve().parents[1], args.apply, args.build)


if __name__ == "__main__":
    raise SystemExit(main())
