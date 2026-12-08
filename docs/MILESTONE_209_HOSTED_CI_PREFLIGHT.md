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


## Hosted CI continuation update (2026-12-07)

**Status remains IN PROGRESS / BLOCKED.** The repository is accessible through the GitHub integration; the user's available device is an Android phone and they do not have a Mac. The project remains Flutter for Android/iOS. A local Windows PC is not required for repository edits or hosted macOS simulator builds, but a Mac is required for local Xcode/device-signing work.

### Run #113 verified evidence

- Run: https://github.com/hirenmodi1008/MyMoneyManager/actions/runs/47698553442
- Source commit: `6389a8a47fd5d9ee616fc17e227f7d52fdd751eb`.
- Dart formatting gate: **success**.
- Flutter checks and iOS simulator build: **success**. The log completed the full Flutter test suite with **803 tests passed**, built the iOS Simulator app and uploaded artifact `my-money-manager-ios-simulator` (artifact ID `16009110820`, 66,586,108 bytes; expires 2026-12-20).
- Flutter checks and Android debug APK: **failure**. The full Flutter test suite completed with **803 tests passed**, then Kotlin compilation failed at `MainActivity.kt:559` because `Build.VERSION.RELEASE` was referenced after the `android.os.Build` import had been removed. Android artifact upload was skipped. No Android APK was produced.

### Corrections after Run #113

- Commit `6bb32d4c93e74acedb1958a2551cf1cf159a6138`: changed `.github/workflows/flutter-ci.yml` to manual `workflow_dispatch` only, disabling push and pull-request triggers to prevent automatic Actions-minute consumption while the account is at its 2,000-minute monthly limit.
- Commit `1ce04e51ea4ddf80da98909483c5554e08421022`: restored the missing `import android.os.Build` in `MainActivity.kt`.
- Verified the current `main` branch points to `1ce04e51ea4ddf80da98909483c5554e08421022`; verified the Build import exists and the workflow has only the manual trigger.
- These are source/repository verifications only. No post-fix Android compilation has run yet.

### Current M209 gate status

- [x] Flutter 3.38.5 toolchain setup observed in hosted jobs.
- [x] Dart formatting gate passed on Run #113.
- [x] Full Flutter tests: 803 passed on both platform jobs in Run #113.
- [x] Analyzer: Run #113 log recorded **518 info diagnostics, 0 warnings, 0 errors**. The script uses `flutter analyze --no-fatal-infos`; info diagnostics remain and are not represented as a zero-diagnostic result.
- [ ] Android debug APK build and upload: blocked by account Actions-minute quota; missing Build import has been corrected in current main but awaits a new build.
- [x] iOS Simulator build and artifact upload succeeded on Run #113 source commit. The current latest source commit has not yet been rebuilt for iOS.
- [ ] Final artifact verification on the latest source revision, including Android APK and iOS Simulator app.

### Actions quota and next safe step

GitHub emailed that the account used 2,000/2,000 included Actions minutes, with the displayed reset date of 2027-01-01. No additional workflow was dispatched. Push/PR triggers are disabled, so ordinary repository commits will not automatically consume Actions minutes. After the quota resets, manually run the workflow once against current `main`, inspect both jobs and both artifacts, and only then close M209. Do not mark Android as passed based on the source correction alone.

The user does not have a PC or Mac. Continue repository-level work through the available GitHub integration and use hosted macOS for simulator builds. The user can install the verified Android APK on their phone when the artifact is available. Physical iOS device validation/signing remains outside this hosted simulator gate and requires suitable Apple signing/device access.


### Analyzer log count clarification (2026-12-07)

A direct count of the Run #113 iOS job analyzer output confirms **518 info diagnostics, 0 warning diagnostics and 0 error diagnostics**. The analyzer command exited successfully under the configured `--no-fatal-infos` policy. The analyzer gate for the stated zero-warning/zero-error requirement is therefore passed, but the project still has 518 informational lints to clean up in a future quality pass; this is not a zero-issues analyzer result.


## Codemagic cloud-build setup (2026-12-07)

- User confirmed the existing GitHub repository has been connected to Codemagic. Added a root-level `codemagic.yaml` to the existing repository; no new project or branch was created.
- Workflow ID: `my-money-manager-cloud-build`; display name: `My Money Manager - Flutter checks, Android APK and iOS Simulator`.
- Pinned Flutter: `3.38.5`; Xcode: `latest`; build instance: `mac_mini_m2`; maximum duration: 120 minutes.
- Workflow invokes the repository's existing `scripts/verify_flutter.sh --all`, so formatting, analyzer, complete Flutter tests, Android debug APK and iOS Simulator build use the same verification path. It collects the Android APK and iOS Simulator `Runner.app` artifacts.
- Android SDK environment and `android/local.properties` are prepared in the same shell step before verification. Existing script generates missing Gradle wrapper and iOS Xcode project scaffolding when needed, preserving current sources.
- No automatic triggering block is configured; start the workflow manually in Codemagic to avoid accidental builds.
- Configuration file verified on `main`: https://github.com/hirenmodi1008/MyMoneyManager/blob/main/codemagic.yaml . Latest configuration commit: `b26d0a66c01d4e8c5afdef7d80f9c55a165dac46`.
- **No Codemagic build has been started or verified yet.** The next action is for the user to select the connected app, select branch `main`, choose workflow `my-money-manager-cloud-build`, and click Start new build. Review the actual logs and artifact list before changing any M209 gate status. Confirm the account's remaining free build allowance before starting; do not enable paid overage.
- M209 remains OPEN until the latest source revision passes all required gates and both artifacts are verified.


## Secure Codemagic-to-GitHub status bridge (2026-12-07)

- Added `scripts/report_codemagic_status.py`. It reads `GITHUB_STATUS_TOKEN` only from the Codemagic process environment, never prints or stores the token, and writes a minimal build record to private-repository path `build-status/codemagic-latest.json` using GitHub Contents API.
- Record fields: provider, repository, branch, source commit, Codemagic build ID/project ID/workflow/build number, success/failure marker, artifact names (not download URLs), build URL and UTC report time.
- Updated `codemagic.yaml`: after `scripts/verify_flutter.sh --all` succeeds it creates a success marker; a Codemagic publishing script runs the status reporter on completion. The reporter is deliberately non-fatal if the optional secret is not configured or reporting fails, so it cannot mask a real app build result.
- Python syntax was validated locally in the assistant runtime. GitHub source changes are committed; no Codemagic run has yet verified the callback end-to-end.
- User setup still required: create a GitHub fine-grained personal access token restricted to repository `hirenmodi1008/MyMoneyManager` with **Contents: Read and write** only; add it in Codemagic as a masked/secure environment variable named `GITHUB_STATUS_TOKEN` (prefer a private variable group assigned to this workflow). Never paste the token into ChatGPT or commit it. No Codemagic API token is required for this bridge.
- Once configured, the next Codemagic build's publishing step will update `build-status/codemagic-latest.json`. ChatGPT can then read that status file through the existing GitHub connection. Until the first callback is verified, status reporting remains unverified.


## Codemagic build failure diagnosis and source correction (2026-12-07)

- User uploaded the full Codemagic report PDF for build `6b16e111519fdb66d5c54884`. The log confirms all **803 Flutter tests passed**. Android `assembleDebug` then failed during native C++ compilation in `android/app/src/main/cpp/restore_fs_inspector.cpp` (17 compile errors).
- Root cause: the JNI adapter was written against an obsolete flattened `InspectionResult` shape (`has_child_stat`, `child_stat`, `has_entry_stat`, `entry_stat`, `has_root_stat_after`, `root_stat_after`) and called removed `InspectDirectoryChildAt`. The current `restore_fs_inspector_core.h` instead returns a vector of `ComponentEvidence` via `InspectDirectoryPathAt`.
- Corrected `restore_fs_inspector.cpp` to read the first component's `child`, `entry`, and `parent_after` evidence, preserve the root stat mapping, and call `InspectDirectoryPathAt(root_fd, std::vector<std::string>{child})`. Added the required `<vector>` include. No security checks were bypassed or removed.
- Correction commit: `774db7acd8f3d69ef06d8f6a8118f7ed40ad69f8`. Re-fetched the committed source and confirmed obsolete field/function references are absent and the current evidence model is used.
- **Not yet compiled or runtime-tested.** A new Codemagic run is required to verify Android C++ compilation. The report available for this run does not establish a successful iOS build; the script stopped at Android failure. Do not mark Android or iOS gates passed based on this source correction.
- Next step: run the existing Codemagic workflow once against the corrected latest `main`, inspect complete logs, and verify APK and iOS Simulator artifacts.


## Codemagic build failure analysis and native JNI correction (2026-12-07)

### Uploaded report evidence

- Build ID shown in Codemagic report: `6b16e111519fdb66d5c54884` (the queued build later ran and failed).
- Flutter formatting completed: 341 files, 0 changed.
- Flutter analyzer ran with configured `--no-fatal-infos` policy.
- Full Flutter test suite: **803 tests passed**.
- Android debug APK build failed in CMake/Ninja while compiling `android/app/src/main/cpp/restore_fs_inspector.cpp` for `arm64-v8a`.
- Compiler reported **17 errors**: JNI adapter referenced obsolete/nonexistent `InspectionResult` fields (`has_child_stat`, `child_stat`, `has_entry_stat`, `entry_stat`, `has_root_stat_after`, `root_stat_after`) and nonexistent core API `InspectDirectoryChildAt`. The current core API exposes `InspectDirectoryPathAt(root_fd, vector<string>)` and stores evidence in `InspectionResult.components`.
- Kotlin declares native method `nativeInspectStagingPath(String, Array<String>)`, but C++ exported `nativeInspectStagingChild(String, String)`. This was an additional JNI symbol/signature mismatch discovered during source review; compilation alone would not detect it.
- Build ended with `BUILD FAILED` and Gradle `assembleDebug` exit code 1. Since the shared script runs Android before iOS under `set -e`, the iOS Simulator build was not reached in this run. No successful APK or iOS artifact is confirmed for this run.

### Source corrections committed

- Commit `0c00328676c7ee91726b66cfacdabcb9424ffbe9`: updated JNI adapter to export the exact Kotlin method name/signature `nativeInspectStagingPath(String, String[])`; converts and bounds-checks up to 32 path components; delegates traversal to the existing `InspectDirectoryPathAt` core API; maps returned component evidence into the established 12-value result array. Removed obsolete core field/function references.
- Commit `099774f1cf352d10ee49082788c1738ccde5c8d3`: added existing native filesystem inspector host-test runner to `scripts/verify_flutter.sh` so future integrated checks exercise safe-component validation, nested traversal, symlink rejection, descriptor identity and filesystem comparison.
- Repository source check confirms Kotlin and JNI native method names now match and obsolete struct references are absent.
- **Not yet Android-build verified.** The next Codemagic build must compile the NDK target and produce the APK before this gate can be marked passed.

### Next build instructions

- Do not infer success from source correction. Run one Codemagic build against latest `main` when the user is ready and free quota is confirmed.
- Review the C++/NDK build output first. Then verify Android APK artifact and iOS Simulator artifact. If Android still fails, preserve the full NDK diagnostics before making another change.


## Latest Codemagic report: Android passes, iOS simulator fails (2026-12-08)

### Verified from the newly uploaded 175-page build report

- Flutter formatting completed with no changed files (341 formatted Dart files in the run).
- Native restore filesystem inspector host tests all passed (safe components, nested traversal, symlink rejection, descriptor identity, filesystem comparison, pinned-root replacement checks).
- Flutter test suite: **803 tests passed**.
- Android debug APK: **built successfully** at `build/app/outputs/flutter-apk/app-debug.apk` after the JNI/core correction.
- iOS Simulator: failed during Xcode build. The report shows repeated Xcode Target Integrity diagnostics because `IPHONEOS_DEPLOYMENT_TARGET` was set to **13.0**, while the installed Xcode 27.2 reports its supported range as **15.0 to 27.2.x**. The captured Flutter output does not expose the underlying compiler diagnostic, so the deployment-target mismatch is a confirmed compatibility issue but is not yet proven to be the only fatal cause.
- The combined script stops at the iOS failure. The iOS artifact is not verified. Android APK build output is confirmed, but artifact upload/download verification is still required.

### iOS compatibility and diagnostics correction

- Commit `e51ba396eeef6c2254e3f916c3324fccefa8db79`: changed tracked `ios/Podfile` platform and all CocoaPods target deployment settings from iOS 13.0 to iOS 15.0, matching the Xcode 27.2 supported minimum.
- Commit `2e51c9e6e7d7e00c5edbaa012fae4671929e794f`: added a generated Runner Xcode project deployment-target alignment step to `scripts/verify_flutter.sh` and enabled verbose Flutter iOS build output so the next report captures the real Xcode compiler/linker error if another issue remains.
- Commit `421838dff0bd60ccbdc809f1094ca0eb5c69506a`: corrected the Python regex replacement syntax in that generated-project patch.
- These are source-level corrections only. They have not yet been validated by a new Codemagic run. Do not mark the iOS gate passed until a new run produces and uploads `Runner.app`.

### Current M209 gate status

- Dart formatting: passed in the latest uploaded run.
- Flutter analyzer: completed under the configured `--no-fatal-infos` policy; no fatal analyzer failure is reported in this run.
- Flutter tests: 803 passed.
- Android debug APK build: passed.
- iOS Simulator build: failed; deployment target corrected, verbose diagnostics enabled; rerun pending.
- Android APK and iOS Simulator artifact upload/download verification: pending.
- M209 remains open.


## Codemagic Xcode compatibility and status bridge hardening (2026-12-08)

**Status remains IN PROGRESS / BLOCKED. No new Codemagic run has been observed after these changes.**

### Current Codemagic configuration

- Workflow remains `my-money-manager-cloud-build`, manual start only, on `mac_mini_m2`.
- Flutter remains pinned to `3.38.5`.
- Xcode is now pinned to `26.6` instead of `latest`, to avoid the observed Flutter 3.38.5 / Xcode 27 `debug_unpack_ios` lipo architecture verification failure.
- The temporary `ARCHS = arm64` workaround was removed. It was not retained as a claimed fix.
- This is a source/configuration mitigation only. A real build on the pinned image is required to verify it.

### Status bridge changes

- `scripts/report_codemagic_status.py` now records Codemagic artifact name, type, URL and MD5 fields from `CM_ARTIFACT_LINKS`, plus an artifact URL map.
- The bridge now reports `success` only when the main verification script reached its success marker and both an APK artifact and an iOS `.app` artifact are present in the publishing metadata.
- Missing build completion or either artifact produces `failure_reasons` in the status JSON.
- The bridge remains non-fatal to publishing so a reporting failure cannot hide the actual build result.
- Commits: `00424d1c7be92f555f9e6931ae28d596b5b16d8c` (Xcode pin), `745c2f009c7bad14e75d8df08105b8327201b541` (artifact URLs and metadata), `8511575a490150a96f26ad003b7cb1248ff6accf` (artifact-required success gate).
- Source inspection confirms the current code and YAML are present on `main`. No live callback has yet created `build-status/codemagic-latest.json`; the path currently returns 404.

### Current evidence and remaining gates

- The prior uploaded Codemagic report confirmed formatting, native host tests and 803 Flutter tests passed, and Android Debug APK build succeeded.
- The same report's iOS Simulator build failed under Xcode 27.2 during Flutter `debug_unpack_ios`; the diagnostic claimed required simulator architectures were absent, while `lipo -info` showed both `x86_64` and `arm64` in the framework.
- The current Xcode 26.6 pin is not yet tested by a subsequent Codemagic run.
- No new Codemagic status JSON or artifact URLs are present in the repository.
- Analyzer evidence from the earlier run: 518 info diagnostics, 0 warnings and 0 errors under `--no-fatal-infos`. Do not describe this as zero informational diagnostics.

### M209 close criteria

- [ ] Formatting passes on the exact current `main` commit.
- [ ] Analyzer reports 0 warnings and 0 errors on the exact current `main` commit.
- [ ] Full Flutter test suite passes on the exact current `main` commit.
- [ ] Android Debug APK builds successfully on the exact current `main` commit.
- [ ] iOS Simulator `Runner.app` builds successfully using Xcode 26.6 on the exact current `main` commit.
- [ ] Codemagic uploads both artifacts and their actual downloadable links/metadata are verified.
- [ ] Status bridge callback writes a matching commit SHA/build ID and truthful result to `build-status/codemagic-latest.json`.

Do not start M210 or close M209 until every checkbox above has evidence. The current connector has no Codemagic build-trigger action, and GitHub Actions quota was previously exhausted; do not dispatch a GitHub Actions run or claim a Codemagic run occurred.