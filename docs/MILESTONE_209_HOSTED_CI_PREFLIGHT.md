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


## Hosted CI continuation update (2026-12-06)

**Current status: IN PROGRESS / BLOCKED.** This section supersedes the earlier statement that GitHub access was unavailable.

### Verified run

- Repository: `hirenmodi1008/MyMoneyManager`, branch: `main`.
- Run #80: https://github.com/hirenmodi1008/MyMoneyManager/actions/runs/47562609595
- Checked-out commit: `64d8e565f8e8c49571d5db8ea2e2c9f0e8cca73c`.
- Formatter job `145807207939`: **success**.
- Android job `145807427364`: **failure**.
- iOS job `145807427343`: **failure**.
- Both platform test runs: **702 passed, 100 failed**.
- Analyzer ran with `--no-fatal-infos` and allowed the script to continue. It reported 519 informational diagnostics. This is not a zero-lint result.
- Artifact list for run #80: **empty**. Android and iOS upload steps were skipped.
- Both platform builds were after the test step and therefore were **not executed**.

### Root causes confirmed from logs

1. **Dependency API mismatch:** `image-4.11.0` calls `ZLibDecoder.decodeLazy`, while the resolved `archive-4.0.9` does not provide that method.
2. **Sensitive derived-key buffer mutation:** backup and profile-key tests hit `Unsupported operation: The bytes are unmodifiable` when `fillRange` was called on extracted cryptography `SensitiveBytes`.
3. **Other remaining runtime/test failures:** transaction validation accessed the fake database before rejecting invalid input; edit of a missing/deleted transaction did not throw as expected; restore pending-marker inspection returned `unknown` instead of the embedded profile ID; notification reconciliation retained an additional scheduled ID; fresh schema test expected one table but schema creation also creates `notification_preferences`.
4. **Source-contract drift:** multiple source tests expect literal snippets that are absent from current source files. Each assertion must be compared to actual behavior and safety invariants before updating the test or implementation. Tests must not be deleted or weakened.

### Changes committed after run #80

- `d5f863f3cdc34e2221dc321915f9df2f45d787a9`: raised direct `archive` dependency minimum from `^4.0.7` to `^4.4.0` to provide the API used by the resolved image decoder.
- `c95f559e874a37e5320c6667de2e3aebfd13fe0d`: derived backup keys are copied to mutable buffers and temporary derived SecretKeys are destroyed.
- `cc69d0e527170172a0000046be72f226cddc32e7`: encrypted backup container destroys temporary SecretKey objects after encryption/decryption.
- `40dcf1ff69f7844cac1b8929f20772d30ab9f485`: master-password rotation copies derived keys into mutable buffers and destroys temporary SecretKey objects.
- `9194b5ef72ebd57c3514b1a5124b337bc67d1c0c`: profile-key envelope KDF paths now return mutable copies and destroy intermediate keys; portable envelope crypto destroys temporary SecretKey objects.

**Important:** These changes have been committed but have **not yet been validated by a subsequent hosted run**. Do not mark any of the above fixes as verified until focused and full CI tests pass.

### Remaining M209 gates

- [x] Pinned Flutter 3.38.5 hosted toolchain setup observed.
- [x] Dart formatting gate passed.
- [ ] Analyzer: rerun and confirm no warnings/errors (informational diagnostics are currently present).
- [ ] Full Flutter test suite: fix all 100 failures and rerun on Android and iOS.
- [ ] Android debug APK build.
- [ ] iOS Simulator build.
- [ ] Upload and verify both artifacts, including names, IDs and sizes.

### Next action

Trigger a hosted workflow against the latest `main` commit `9194b5ef72ebd57c3514b1a5124b337bc67d1c0c`, then inspect exact job logs. The current repository connector exposes run inspection and rerun operations but no workflow-dispatch action; the old run #80 cannot validate commits created after it. Until a new run is available, leave all affected gates unverified and keep M209 open.
