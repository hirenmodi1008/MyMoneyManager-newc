# Milestone 209: Hosted Flutter CI Preflight

## Status

**IN PROGRESS / BLOCKED.** This milestone's completion gate requires a real hosted GitHub Actions run. No such run is claimed or recorded in this report.

## Baseline and project control

- Baseline: `MyMoneyManager_M208_Platform_Validation_Release.zip`.
- Baseline ZIP integrity: passed; 1,062 entries.
- Continued from the latest available `MyMoneyManager_M209_CI_Preflight_Blocker(1).zip`; ZIP integrity passed with 1,063 entries.
- Read the complete permanent `PROJECT_MASTER_PLAN.md` and Milestone 208 report before implementation.
- Pinned Flutter version: `3.38.5`.

## CI workflow inspection

- `.github/workflows/flutter-ci.yml` contains separate `android` (Ubuntu) and `ios` (macOS) jobs.
- Both jobs install Flutter from `.flutter-version`, print toolchain versions, invoke `scripts/verify_flutter.sh` with the platform-specific target and upload the corresponding artifact.
- The archive does not contain `.git` metadata, a remote repository URL, owner/name or a GitHub Actions run identifier.
- The user confirmed that no GitHub connection is available. The project archive also has no `.git` metadata or repository identity, so a hosted run cannot be triggered or inspected from this workspace.
- The workflow already supports manual execution through `workflow_dispatch`, in addition to pushes to `main`/`master` and pull requests. A GitHub repository owner can run it from the Actions tab after the project is present in that repository; this workspace cannot verify that run without access to its result.

## Defect found and fixed

The first full Python suite run found `test_project_master_plan_guard.py` hard-coded to active milestones 204–208 and README milestone 204. This became stale after the permanent plan rolled over to 209–213.

Updated the test to:
- read the current milestone number from the permanent project plan;
- extract the active five-milestone table and assert five consecutive rows starting at that milestone;
- assert README's latest completed milestone is one before the current in-progress milestone.

This is a test-maintenance fix; it does not change financial application behavior.

## Validation actually run

- Project plan guard focused tests: **4 passed** after the fix.
- Milestone 208 platform validation tests: **6 passed**.
- Historical CI release-gate tests: **7 passed**.
- Flutter setup/reconciliation tests: **4 passed**.
- `bash -n scripts/verify_flutter.sh`: passed.
- `bash -n scripts/setup_flutter.sh`: passed.
- PyYAML workflow parse and static contract check: passed; `workflow_dispatch`, Ubuntu Android job, macOS iOS job, Flutter setup, shared verification script and artifact uploads are present.
- `bash scripts/verify_flutter.sh --checks`: exit 10, expected fail-closed result because Flutter/Dart are not on PATH.
- Re-run full Python tooling suite with `PYTHONTRACEMALLOC=5` and `-W always::ResourceWarning`: **1,055 passed, 0 failed, 0 ResourceWarnings**.
- Python interpreter emits a separate spreadsheet-runtime warmup `RemoteError` during startup; test discovery and execution continue successfully.

## Not executed / not proven

- No actual GitHub Actions run was triggered or observed.
- Flutter/Dart formatting, analyzer and Dart tests were not run.
- Android APK and iOS simulator builds were not run.
- No physical-device tests were performed.
- No CI success or release-readiness claim is made.

## Required to unblock

When a GitHub repository becomes available, push/import this project and run `.github/workflows/flutter-ci.yml` from the Actions tab using **Run workflow** (the workflow has `workflow_dispatch`). Record the exact run URL, commit SHA, Android job result, iOS job result, artifacts and logs. Fix every in-scope issue and rerun before marking Milestone 209 complete. Until then, keep the milestone blocked; do not skip to M210 or claim hosted CI success.
