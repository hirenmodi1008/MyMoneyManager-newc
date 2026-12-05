#!/usr/bin/env python3
"""Safely generate missing Flutter Android/iOS native scaffolding.

Run from the Flutter project root:
  python3 tooling/generate_native_scaffolding.py          # dry run
  python3 tooling/generate_native_scaffolding.py --apply # create missing files

Requires a locally installed Flutter SDK. Existing native files are never
overwritten. The script generates in a temporary directory, then copies only
missing files and normalizes generated app identifiers.
"""
from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

APP_ID = "com.hirenmodi1008.mymoneymanager"
ORG = "com.hirenmodi1008"
PROJECT_NAME = "my_money_manager"
MAIN_ACTIVITY_RELATIVE = Path(
    "android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt"
)


def missing_files(source: Path, destination: Path) -> list[Path]:
    return sorted(
        (item.relative_to(source) for item in source.rglob("*") if item.is_file()
         and not (destination / item.relative_to(source)).exists()),
        key=lambda item: item.as_posix(),
    )


def copy_missing_files(source: Path, destination: Path) -> list[Path]:
    """Copy missing files only. Never replace an existing file."""
    copied: list[Path] = []
    for relative in missing_files(source, destination):
        # MainActivity is handled separately so generated package folders do
        # not leave a second Android launcher activity in the project.
        if relative.name == "MainActivity.kt" and "src" in relative.parts:
            continue
        source_file = source / relative
        target_file = destination / relative
        target_file.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source_file, target_file)
        copied.append(relative)
    return copied


def install_main_activity(generated_android: Path, project_root: Path) -> bool:
    candidates = list(
        (generated_android / "app/src/main/kotlin").rglob("MainActivity.kt")
    )
    if not candidates:
        return False
    target = project_root / MAIN_ACTIVITY_RELATIVE
    if target.exists():
        return False
    source_text = candidates[0].read_text(encoding="utf-8")
    source_text = re.sub(
        r"(?m)^package\s+[A-Za-z0-9_.]+\s*$",
        f"package {APP_ID}",
        source_text,
        count=1,
    )
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(source_text, encoding="utf-8")
    return True


def normalize_android_identity(project_root: Path) -> None:
    gradle = project_root / "android/app/build.gradle.kts"
    if gradle.is_file():
        content = gradle.read_text(encoding="utf-8")
        content = re.sub(r'(?m)^\s*namespace\s*=\s*"[^"]+"',
                         f'    namespace = "{APP_ID}"', content)
        content = re.sub(r'(?m)^\s*applicationId\s*=\s*"[^"]+"',
                         f'        applicationId = "{APP_ID}"', content)
        gradle.write_text(content, encoding="utf-8")


def normalize_ios_identity(project_root: Path) -> None:
    pbxproj = project_root / "ios/Runner.xcodeproj/project.pbxproj"
    if pbxproj.is_file():
        content = pbxproj.read_text(encoding="utf-8")
        content, replacements = re.subn(
            r"(PRODUCT_BUNDLE_IDENTIFIER\s*=\s*)[^;]+(;)",
            rf"\g<1>{APP_ID}\g<2>",
            content,
        )
        if replacements == 0:
            raise RuntimeError(
                "Generated Xcode project has no PRODUCT_BUNDLE_IDENTIFIER entries."
            )
        pbxproj.write_text(content, encoding="utf-8")


def generate(project_root: Path, apply: bool) -> int:
    project_root = project_root.resolve()
    flutter = shutil.which("flutter")
    if not flutter:
        print("ERROR: Flutter SDK was not found on PATH. No files changed.")
        return 2

    with tempfile.TemporaryDirectory(prefix="mmm_flutter_native_") as temporary:
        generated_root = Path(temporary) / PROJECT_NAME
        command = [
            flutter, "create", "--no-pub", "--platforms=android,ios",
            f"--org={ORG}", f"--project-name={PROJECT_NAME}",
            str(generated_root),
        ]
        print("Generation command:", " ".join(command))
        if not apply:
            print("DRY RUN: Flutter would generate fresh Android/iOS templates.")
            print("No files changed. Re-run with --apply to merge missing files.")
            return 0

        result = subprocess.run(command, check=False)
        if result.returncode != 0:
            print(f"ERROR: flutter create exited with {result.returncode}.")
            return result.returncode

        copied: list[str] = []
        for platform in ("android", "ios"):
            generated_platform = generated_root / platform
            destination_platform = project_root / platform
            if not generated_platform.is_dir():
                raise RuntimeError(f"Flutter did not generate {platform}/.")
            for relative in copy_missing_files(generated_platform, destination_platform):
                copied.append(f"{platform}/{relative.as_posix()}")
            if platform == "android":
                if install_main_activity(generated_root / "android", project_root):
                    copied.append(MAIN_ACTIVITY_RELATIVE.as_posix())

        normalize_android_identity(project_root)
        normalize_ios_identity(project_root)

        print(f"Copied {len(copied)} missing native files:")
        for item in copied:
            print(f"  + {item}")
        print("Existing files were preserved.")
        print(f"Android namespace/applicationId: {APP_ID}")
        print(f"iOS PRODUCT_BUNDLE_IDENTIFIER: {APP_ID}")
        print("Run the native scaffold audit and platform builds next.")
        return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true",
                        help="generate and copy missing native files")
    args = parser.parse_args()
    try:
        return generate(Path.cwd(), args.apply)
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"ERROR: {error}")
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
