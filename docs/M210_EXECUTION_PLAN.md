# My Money Manager: Execution Plan, Current Status and Chat Resume

**Repository:** `hirenmodi1008/MyMoneyManager`  
**Active branch:** `m210-native-fault-injection-foundation`  
**Active PR:** [#1](https://github.com/hirenmodi1008/MyMoneyManager/pull/1)  
**Current milestone:** M210, Restore Compensation Platform Durability Audit  
**Status:** IN PROGRESS. Keep PR #1 open, draft and unmerged.  
**Last plan review:** 2026-12-12

## 1. Purpose and authority

This is the operational execution plan. Read it together with the complete `PROJECT_MASTER_PLAN.md` and `docs/BUG_REGISTER.md` before doing any work. The master plan remains authoritative for the permanent product goal and engineering requirements. The bug register is authoritative for reported defects and their evidence/status. This file controls execution order and current priorities.

Do not restart, redesign, create a replacement project, switch to an old archive, or start M211 while M210 is open. Continue on the active branch and PR. Do not merge or close PR #1 without explicit user approval.

## 2. User-reported release-blocking problems

The user tested a recent Android build and reported that core functions are unusable or unreliable:
- On a subsequent app launch, typing the Master Password, erasing characters and retyping causes previously erased characters to appear again.
- Expected built-in/static categories, including familiar TrackWallet-style categories, are missing.
- Manual category creation does not work for the user.
- Profile functionality produces multiple errors / does not work as expected.
- Adding a category and adding a bank account fail for the user.
- The user reports that most of the app's features do not work in actual use.

These are user-observed reports, not yet reproduced in a controlled test. Do not dismiss them because source code contains screens or repository methods. Do not claim that 99% of features are objectively broken without a full inventory. Treat core workflows as release blockers until independently tested on a fresh install and an existing installation.

## 3. Execution priorities

### P0 - Release blockers: security, onboarding and profile lifecycle
1. Reproduce the second-launch password erase/retype issue on the user's Pixel 6 Pro or a controlled Android device. Capture exact steps, Flutter logs and widget/controller state. Check for stale controller listeners, duplicate controller ownership, autofill/IME composing state, widget reuse and focus lifecycle. Fix the underlying cause, not just the symptom.
2. Verify first-run Welcome -> Create Master Password -> confirmation -> create first profile -> create/open database -> Dashboard.
3. Verify subsequent launch -> app-level unlock -> select profile -> profile Master Password -> open encrypted database -> Dashboard. Make the two unlock stages explicit and consistent with the agreed UX.
4. Verify create, list, select, switch, close, reopen and relaunch for at least two independent profiles. Confirm each profile sees only its own data.
5. Verify failed password, wrong profile password, locked database, interrupted profile creation and registry errors. No orphaned/partially-created profile may be silently presented as healthy.

### P1 - Essential finance setup
6. Add and test deterministic, versioned default category seeding for every newly provisioned profile database. Include useful income and expense parent categories and subcategories, stable IDs or idempotent deterministic keys, correct kind, system/user ownership, and migration-safe behaviour. Never duplicate seeded rows on reopen or upgrade. Do not silently seed into an existing profile without a migration/explicit safe policy.
7. Verify manual category creation, rename, subcategory creation, archive rules, category filtering and persistence after restart. Validate uniqueness and parent/kind consistency at repository/database boundaries.
8. Verify Bank, Cash, Savings and other supported account creation, opening balance, currency code, optional last four digits, list, rename, archive and persistence. Preserve INR/USD separation.
9. Verify transaction creation and retrieval for Income, Expense and Transfer using created accounts/categories. Validate balances, history, dashboard and reports against the same records.

### P1 - Existing import and user workflows
10. Verify TrackWallet CSV import with a real user-provided sample, preview, mapping, duplicate handling and explicit commit. Do not assume compatibility without sample evidence.
11. Smoke-test every currently exposed navigation destination and major feature. Classify each as PASS, FAIL, BLOCKED or NOT TESTED. Do not mark a feature working merely because its screen opens.

### P2 - M210 restore durability and release verification
12. Continue the existing restore compensation durability audit. Keep destructive restore, canonical replacement and rollback execution fail-closed until all platform-specific durability and fault-injection gates pass.
13. Verify latest iOS and Android native promotion tests, Dart format/analyze/tests, Android Gradle/JUnit and APK, iOS host tests and Simulator build on the exact current HEAD.
14. Verify backup/restore and recovery only after the underlying restore transaction is safe. Do not advertise new-device restore or Google cloud sync as working before complete implementation and validation.
15. Produce an integrated release candidate, exact commit/branch, build artifact metadata, checksums, test counts, known defects and device test results.

## 4. Mandatory workflow for each defect

For every bug:
1. Record exact user-visible symptom and reproduction steps.
2. Identify app version/build number, platform/device, active branch/commit and profile state.
3. Reproduce before changing code whenever possible.
4. Trace UI -> state/controller -> repository -> database/native service. Identify the actual failing boundary.
5. Add a regression test that fails before the fix and passes after it. Prefer behaviour tests over source-text assertions.
6. Implement the smallest safe root-cause fix consistent with the permanent architecture.
7. Run focused tests, then relevant broader tests. Record exact commands and counts.
8. Build the affected platform and verify the workflow on a device/emulator where available.
9. Update `docs/BUG_REGISTER.md` with evidence, commit, test/build status and retest outcome.
10. Update this plan and `PROJECT_MASTER_PLAN.md` when execution order or milestone gates change.

Never mark FIXED based only on a source edit. Use these statuses: REPORTED, INVESTIGATING, REPRODUCED, FIX IMPLEMENTED, TESTED, DEVICE VERIFIED, CLOSED. A defect is CLOSED only after appropriate regression and device validation, or a clearly stated non-device closure gate approved by the user.

## 5. Verification matrix required before calling core workflows usable

| Workflow | Minimum evidence |
|---|---|
| First launch/password setup | Fresh install; set password; mismatch/invalid cases; relaunch and unlock |
| Password erase/retype | Reproduce repeated erase/retype, selection, show/hide, paste, autofill and IME interactions; assert exact controller value |
| Profile lifecycle | Create two profiles; switch/reopen/relaunch; wrong password; verify isolation |
| Default categories | New profile seeded once; expected income/expense categories; no duplicates after relaunch |
| Manual category | Create/rename/subcategory/archive; query database after reopen |
| Bank account | Create bank/cash/savings; validate opening balance, currency and persistence |
| Transactions | Income/expense/transfer; account balances, category totals, dashboard/history reconciliation |
| TrackWallet import | Real sample, preview, mapping, duplicate detection, confirmed import and persisted results |
| App-wide smoke test | Every visible route recorded PASS/FAIL/BLOCKED/NOT TESTED with evidence |

## 6. Current verified technical observations (not proof of runtime success)

- The current branch contains `CategoriesScreen`, `AccountsScreen`, `ProfilesScreen`, the profile registry/session services, and repository code. Their presence does not prove the workflows function on-device.
- `FinanceSchema` creates the `categories` and `accounts` tables. In the inspected schema creation path, no default-category insertion/seed routine was found. This is a concrete implementation gap to trace through profile provisioning and migrations before adding the seed.
- `CategoriesScreen` loads categories from the active profile database and requires both active profile ID and active database handle.
- `AccountsScreen` likewise requires an active profile ID and active database handle. Its create handler writes through `AccountRepository`, but no successful user-device result has been established.
- `TransactionEntryScreen` captures account/category/profile load failures in `_loadError`; the 2026-12-09 audit found the field was not rendered. Commit `906b7a5663718b46d18b7bd4d84b9e7ebcd6162e` adds a visible error state and retry action; source-contract guard `e31c81df049d6665d191b378918b73895bf89169` is authored but unexecuted. This is not evidence that the integrated workflow now passes.
- `ProfilesScreen` creates a registry profile, provisions its database, adopts the database handle and optionally activates notifications. Failures can occur across these distinct stages; tests must cover partial failure and retry.
- `AppLockScreen` unlocks the app session using the Master Credential service. Profile database opening is a separate profile-selection/session operation. The UI flow must make this distinction clear and must not strand the user between the two stages.
- No current-turn reproduction, Pixel runtime log, Flutter test result or latest Codemagic build result has been provided for the user's newly reported failures. Treat them as open, not fixed.
- Latest recorded M210 branch HEAD before this plan update: `4dff095d68dbeb882cb6ac0a018af80cca18b7b0`. The iOS staged-file open now includes `O_NONBLOCK | O_NOFOLLOW` with identity checks; this is source-reviewed only, not current-HEAD runtime/device validation.
- Latest recorded GitHub Actions run #254 had Android and formatter jobs fail before any steps were recorded, and iOS queued. This is not evidence that source tests ran or failed. A fresh hosted Codemagic verification against the exact current branch HEAD is still required.

## 6A. BUG-001 existing-install password field follow-up (2026-12-09)

- Inspected the exact current PR HEAD `9a89d46a224b5dbabc2e7eae78ed4efdb857e156`, not the older recorded onboarding commit.
- The first-launch password field already requested `TextInputType.visiblePassword`; the existing-install `AppLockScreen` did not. Its other safeguards (autocorrect/suggestions disabled, password autofill hint and smart punctuation disabled) were present.
- Added the same explicit visible-password keyboard type to the existing-install field and a stable widget key.
- Added a widget regression for a configured existing installation: open password fallback, enter text, erase/retype, assert exact controller contents, then toggle show/hide and assert the value is unchanged.
- This is a source-level mitigation plus a regression test. It does not establish the reported physical Android IME failure's root cause or prove the test passes.
- Verification blocker: run `48307459292` was associated with the previously inspected HEAD `9a89d46a224b5dbabc2e7eae78ed4efdb857e156`; formatter and Android jobs failed with no workflow steps, while iOS remained queued. No workflow run was returned for the new source/test commits. No Dart or native source test result is available. Pixel 6 Pro device verification remains required.
- Source/test implementation commits: `b04eca57b9fc6dc21ff17c1d5441e7be69055ef8` and `f6e0cba414dce72b90058e331525c2d9e026e519`. The live PR HEAD is intentionally re-read from GitHub after documentation commits; no test result is implied by a documentation commit.

## 6B. Native production-coordinator reality check (2026-12-09)

The earlier design document's "Android production methods call Os directly/no injectable seam" gap became stale after the implementation landed. Reinspection of the exact live PR source confirms:

- Android production staged promotion delegates to `StagedPromotionCoordinator(AndroidPromotionFileOperations())` from `MainActivity`. The coordinator owns the link/sync/identity-check/unlink/sync order.
- Kotlin test sources now exist for staged promotion, durable journal write/append, process locking and append integration. JUnit 4.13.2 is configured in `android/app/build.gradle.kts`.
- iOS `AppDelegate.swift` contains injectable journal-write and staged-promotion coordinator protocols; the Darwin production adapter supplies POSIX operations. The host runner extracts these production coordinator blocks and compiles Swift test executables.
- These are real source-level implementation advances, but no current-HEAD Kotlin/JUnit or Swift host-test pass has been obtained. Android APK and iOS Simulator builds, device interruption and real power-loss evidence remain outstanding.
- The design record was updated to reflect implementation versus verification accurately. Destructive restore remains disabled.

## 6C. BUG-004 profile-switch credential safety (2026-12-09)

Source inspection found a concrete profile lifecycle defect: `switchProfile` closed the active database before checking whether the supplied master password was correct. A mistyped password could therefore close a working profile. The profile picker also updated the registry's in-memory selected ID before the target database had opened.

Implementation committed on the active M210 branch:
- `ProfileDatabaseSessionController.switchProfile` verifies the credential before closing the current handle.
- The successful verification is carried into the internal open request, avoiding a second expensive password derivation.
- `ProfilesScreen._select` updates registry selection only after the target database open succeeds.
- Added two controller regression tests: wrong password preserves the active profile and its live handle; a pending credential verification does not close the old handle until verification succeeds.

Files changed:
- `lib/core/security/profile_database_session_controller.dart`
- `lib/features/profiles/presentation/profiles_screen.dart`
- `test/core/security/profile_database_session_controller_test.dart`

Implementation commits: `691ba032cb17b3f0291a6dea4a5153401e51b3ea`, `75b92fc4260a86958af2a650baae48a53a4730b4`, `6bb6519d1b61599cab72e19c26b11d46ebfd16fa`.

Verification: no Flutter SDK/test result is available. These tests are not claimed to pass. Remaining BUG-004 work includes profile-create partial-failure compensation, persisted/relaunch selection behaviour, two-profile database data-isolation tests, recovery/retry, and Pixel device verification. Do not close BUG-004.

## 6D. BUG-004 failed profile provisioning compensation (2026-12-09)

A further source audit confirmed that profile creation wrote the encrypted registry entry before database provisioning. A failed provisioning attempt could leave a visible profile record without a successfully created database.

Implementation committed on the active M210 branch:
- Added `MasterPasswordProfileDatabaseProvisioner.hasRecoverableDatabaseKey` so the UI can distinguish a cleanly rolled-back provisioning attempt from a failure that left a wrapped key.
- Added `ProfileRegistry.removeAfterFailedProvisioning`, a narrowly documented compensation operation for a newly registered profile.
- `ProfilesScreen._create` now attempts compensation after a failed creation. It removes the registry entry only when the provisioner confirms that no wrapped database key remains. If key state cannot be checked, or a wrapped key remains, it preserves the registry record and explains that recoverable encrypted material was retained.
- Added tests for removing only the failed profile while preserving an existing profile, harmless handling of an absent registry record, and reporting wrapped-key state from the provisioner. Added fault-injection tests for database-open failure: successful deletion must remove the wrapped key, while deletion failure must retain the wrapped key and database material so the registry is not discarded.

Files changed:
- `lib/features/profiles/presentation/profiles_screen.dart`
- `lib/core/profiles/profile_registry.dart`
- `lib/core/database/master_password_profile_database_provisioner.dart`
- `test/core/profile_registry_test.dart`
- `test/core/master_password_profile_database_provisioner_test.dart`

Implementation commits: `54e310d67e80d83621a75971a6229520c1dc3697`, `723d8b83973a7d1d50ae7768f288d15c79626141`, `e454016a786cc99e5a1fb77c202f045c0a72f39d`, `812e47663a530e5d178606e8043caa7b4ffa8f3b`, `28699af6ea3224d9e8f32c78ae2d356e93a5486f`, `a9fdeb42cd7bc29c2dc5950556231072a9f75202`.

Safety boundary: if a wrapped key remains, the registry record is intentionally not removed. This avoids discarding a potentially recoverable database key, but does not itself repair a partial database or guarantee that the profile can be opened. That recovery path and fault-injection cases remain open.

Verification: no Flutter SDK/test result is available. Tests are source-added only and must not be described as passing. BUG-004 remains open.

## 6E. BUG-004 two-profile data-isolation regression (2026-12-09)

Added a controller-level regression test to prove that the session layer keeps profile-owned records separated while switching:
- Opens the Personal profile and inserts independent account, category and transaction records.
- Switches to Shop and inserts different account, category and transaction records.
- Switches back to Personal and checks that only Personal rows are visible.
- Switches back to Shop and checks that only Shop rows are visible.
- Asserts that only the selected profile handle is registered as active after the final switch.

File changed:
- `test/core/security/profile_database_session_controller_test.dart`

Commit: `2ff82a74e231260dbd3a8dabd4a9ef7855bb2ff4`.

Test status: source-added only; not executed. This test uses an in-memory profile-keyed fake database to verify controller/session isolation. It does not prove SQLCipher file persistence, schema-level foreign-key isolation, app relaunch behaviour, or Android/iOS device correctness. Those remain required before BUG-004 can close.

## 6F. Real SQLCipher two-profile isolation and reopen coverage (2026-12-09)

Expanded the existing device integration test `integration_test/profile_sqlcipher_test.dart`:
- Creates two independently encrypted SQLCipher profile databases.
- Inserts accounts, categories and transactions using the same record IDs in both profiles, but different category names, transaction amounts and notes.
- Checks that each database returns only its own category and transaction data.
- Checks that a repository bound to the second profile rejects the first profile's database handle.
- Closes both database handles, reopens each database using its own profile key, and verifies the corresponding category and transaction data persisted independently.

Commit: `3a0c62af12757b8e938a7bc87ebc05029d240051`.

This is an integration-test source expansion, not a test pass. It exercises the real SQLCipher factory and profile-bound repositories when run on a supported Android/iOS test target. The separate session-controller test exercises switching semantics with an in-memory fake. Both layers must pass before the profile-isolation gate is considered verified.

## 6G. BUG-004 app relaunch and explicit profile reopen flow (2026-12-09)

A startup-flow review found that the app-level password unlock only unlocked the UI session. It did not reopen any SQLCipher profile database. Because the global router originally started at Dashboard, a fresh process could display the financial workspace route while `ProfileDatabaseSessionController.activeDatabaseHandle` was still null. The registry's active profile selection is also in-memory and is not restored after process restart.

Implemented a fail-closed navigation flow:
- Changed the router initial location from `/dashboard` to `/profiles`.
- Added an explicit `onUnlocked` callback to `AppSessionGate` and `AppLockScreen`.
- On successful master-password unlock or biometric unlock, the app navigates to `/profiles`.
- The Profiles screen still requires the master password when opening a selected profile. Its existing switch flow verifies credentials, unwraps the profile-bound key and opens the SQLCipher database before committing registry selection.
- Failed authentication does not invoke the navigation callback.
- First-launch setup retains its existing explicit route to `/profiles?firstRun=1`.

Files changed:
- `lib/app/router/app_router.dart`
- `lib/app/app.dart`
- `lib/features/security/presentation/app_session_gate.dart`
- `lib/features/security/presentation/app_lock_screen.dart`
- `test/features/security/presentation/first_launch_setup_screen_test.dart`

Test added: `successful app unlock navigates to profiles for explicit database reopen`. It first submits an incorrect password and asserts the lock screen remains visible, then submits the correct password and asserts navigation to Profiles. The existing lock-screen password-edit test was updated for the callback. Test source has not been executed.

CI observation: GitHub Actions run `48312125603` is attached to prior HEAD `7456d440aa349a6f3b9627eb6b7bd40882cada5c`. Flutter setup/format and Android jobs reported immediate failure with empty step lists and no runner name; iOS remained queued. No formatter, analyzer, unit-test or build step ran, so this is not evidence of a Dart source failure or pass. The latest source HEAD after this run has not yet received a usable CI result.

Safety note: this does not automatically restore a profile database or persist the last selected profile. It deliberately requires a user to select a profile and re-enter the master password after app restart or session lock. End-to-end device relaunch, encrypted DB reopen, notification reactivation and incorrect-password tests remain required.

## 6S. Restore verification connection close failure must preserve recovery artifacts (2026-12-09)

Restore close-failure audit found two unsafe cleanup paths:
1. If the initial staged-database probe's native close failed, the outer `finally` still deleted the stage file.
2. If the final replacement verification connection's native close failed, the catch block treated it as an ordinary verification failure and deleted the replacement/renamed rollback while the connection might still be open.

Implemented fail-closed handling:
- Preserve the stage file and abort before touching the current target when the initial probe cannot be confirmed closed.
- Preserve both replacement target and rollback file when final verification cannot be confirmed closed; do not delete/rename either file.
- Release the profile mutation gate in all cases so a controlled recovery attempt can proceed.

Source-contract tests were added but not run. Production native close fault injection, recovery enumeration and Android/iOS validation remain required. BUG-008 remains open.

## 6T. Discover and block file-level interrupted SQLCipher restores (2026-12-09)

A restart audit found that the existing `BackupRestoreCrashRecovery` scanner discovers restore-commit journals, but does not enumerate the SQLCipher factory's separate `.restore-stage` and `.restore-rollback` files. Those files were rejected only when another restore began; normal profile opening was not blocked.

Implemented:
- Read-only scan of the SQLCipher database directory for per-profile `.restore-stage` / `.restore-rollback` files and their WAL, SHM and journal sidecars.
- Scan uses `followLinks: false`, returns only profile IDs and artifact basenames, and does not delete, rename or open artifacts.
- Profile database open, create, delete and restore now fail closed when file-level restore artifacts remain.
- Restore recovery review lists these artifacts with a manual-review warning and no automatic cleanup action.
- Backup restore preflight blocks if file-level artifacts are present.
- When a journal and file-level artifacts coexist for one profile, the recovery UI disables journal rollback. The recovery handler rechecks artifacts before proceeding and blocks if inspection fails or artifacts appear, because the current rollback executor cannot consume unresolved factory-level stage/rollback files.
- Added a Dart filesystem test for multiple profiles, stage/rollback and sidecar names, stable ordering, unrelated-file exclusion, symlink inventory without following targets, missing roots and invalid roots.
- Added source-contract regression guards. Neither the Dart filesystem test nor the source-contract checks have been executed in this environment.

Limitations:
- This is discovery and containment, not an automatic recovery executor.
- No file is promoted, rolled back, or deleted by the inventory.
- Runtime Dart tests, native close-failure injection, restart/device tests and Android/iOS validation remain outstanding. BUG-008 stays open.

## 6U. Read-only SQLCipher restore layout classification (2026-12-09)

Added `SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreLayoutInDirectory` as a read-only, per-profile structural classifier.

Covered layouts:
- Canonical target + stage; canonical target + rollback; canonical target + both.
- Missing target + stage; missing target + rollback; missing target + both.
- Sidecars without their main stage/rollback file.
- Unknown restore-shaped names, symlinks and non-regular filesystem entries are classified ambiguous.
- A clean layout is reported only when no restore artifacts are present and the canonical entry, if present, is a regular file.

The snapshot records target/stage/rollback presence and sidecar names. It does not open SQLCipher, authenticate a key, infer a valid generation, or mutate any path. The result is not yet connected to a recovery executor or a UI action. A separate authenticated recovery protocol remains mandatory. Added 13 Dart filesystem behavior tests; not executed because Flutter/Dart SDK is unavailable in this environment. BUG-008 remains open and all restore mutations remain fail-closed.

## 6R. SQLCipher factory create/delete close-failure retention (2026-12-09)

Audit of every `_openHandles.remove` call found two more unsafe lifecycle paths:
- `create()` removed an existing connection before awaiting close.
- `delete()` did the same, then would delete the database file after close if no exception occurred.

Both now retain the registered handle until native close succeeds and remove only the identical instance after success. A failed close aborts the subsequent filesystem operation. Source-contract regression guards were added but not run. BUG-004 remains open pending executable native adapter tests and device verification.

## 6Q. SQLCipher factory close retry retention (2026-12-09)

A deeper lock-path audit found the factory layer had the same early-detach flaw: `_openHandles.clear()` ran before native handle close. A close exception lost the factory's retry reference even when the session controller retained its handle.

Implemented in `SqlCipherProfileDatabaseFactory._closeAllAndWaitForOpening()`:
- Snapshot stable map entries without clearing the registry.
- Await each handle close, then remove only if the same handle remains registered.
- Leave failed closes registered for a later retry.

A source-contract regression guard was added. It has not been run. Real SQLCipher native failure injection and Android/iOS retry verification remain required. BUG-004 remains open.

## 6P. BUG-004 lock must retain handles after native close failure (2026-12-09)

A follow-up audit found that the retryable-handle change in `closeProfile()` had not been applied to `closeAll()`. The lock path still cleared the handle map and active profile before awaiting native close.

Implemented:
- Remove each session handle only after its native close succeeds.
- Preserve active-profile ID while its handle remains registered after a failure.
- Skip factory-wide close after a session-handle failure, avoiding a hidden second close that could leave a stale controller reference. Delayed opens remain invalidated by lifecycle generation and close their returned handle when they settle.
- Add a regression test injecting a one-time close failure during `closeAll()`, followed by a successful retry.

**Verification boundary:** test authored but not run. Pending-open/lock races, native adapter fault injection and Android/iOS runtime validation remain open. BUG-004 remains open.

## 6O. BUG-004 native close failure must preserve retryable handle (2026-12-09)

Source audit found that `closeProfile()` removed the handle from the session map before awaiting native close. If the native close threw, the controller lost its reference while the SQLCipher factory could still retain an open handle.

Implemented:
- Keep the handle and active-profile ID until native close succeeds.
- Coalesce concurrent close requests for the same profile.
- Make full `closeAll()` wait for in-flight profile closes, then retry handles still registered after a failed close.
- Add a Flutter regression test with an injected one-time native close failure, checking state preservation and successful retry.

**Verification boundary:** test authored but not run. Native close fault injection, lock/close races and Android/iOS runtime verification remain open. BUG-004 remains open.

## 6N. BUG-004 preserve active profile during new-profile provisioning (2026-12-09)

A further lifecycle audit found that the existing profile was closed before the new profile database had been created and opened. This meant a failed new-profile provisioning attempt could unnecessarily leave the user without an active database.

Changed `ProfilesScreen._create()` to:
1. Verify the master password.
2. Recover any pending password rotation.
3. Create the new registry record and provision/open its encrypted database while the old profile remains active.
4. Close only the previous profile session using `closeProfile(previousProfileId)` after the new handle is successfully returned. Do not call factory-wide `closeAll()` here because it would also close the newly provisioned handle.
5. Adopt the new handle.

Added a source-order regression guard verifying provisioner creation precedes `closeAll()`, and `closeAll()` precedes handle adoption.

**Verification boundary:** not executed. The SQLCipher integration/device workflow must confirm that provisioning one profile while another profile remains open is supported on Android and iOS. BUG-004 remains open.


A source audit found that profile creation closed every active SQLCipher handle before the provisioner checked the supplied Master Password. A mistyped password could therefore disrupt the currently open profile despite creation failing.

Implemented in `lib/features/profiles/presentation/profiles_screen.dart`: verify the supplied password through the shared credential service before password-rotation recovery, `databaseSession.closeAll()`, or registry creation. The provisioner independently verifies again before wrapping a new database key.

Added `test_profile_create_verifies_master_password_before_any_mutation` to `test/tooling/test_profile_database_lifecycle_regressions.py`. It asserts verification precedes recovery, active database closure and registry creation.

**Verification boundary:** source change and guard are committed, but neither the Python guard nor Flutter tests/analyzer/build have been run in this environment. BUG-004 remains open pending actual execution and wrong-password runtime verification.


Implementation refinement: the SQLCipher factory tracks all open profile handles, so factory-wide close would close the newly created handle too. The final flow closes only the previous profile by ID before adopting the new handle. The source guard also asserts that this flow does not call `closeAll()`.
## 7. Active milestone rule

M210 remains the active milestone. The user-reported P0/P1 core-workflow defects are now explicit release-blocking acceptance gates and must be tracked within the current execution programme before the app is represented as usable. Continue the existing M210 restore durability audit in parallel only where it does not displace reproduction and repair of core user workflows. Do not declare M210 complete while its restore gates or these newly added core-workflow release gates remain open. Do not start M211.

## 8. New-chat resume instructions (repository-backed)

At the start of any new chat or work session:
1. Identify repository `hirenmodi1008/MyMoneyManager` and branch `m210-native-fault-injection-foundation`.
2. Read `PROJECT_MASTER_PLAN.md` in full.
3. Read `docs/M210_EXECUTION_PLAN.md` and `docs/BUG_REGISTER.md` in full.
4. Inspect the current branch HEAD, PR #1 status and latest CI/Codemagic run for that exact commit. Do not trust stale IDs or prior build results.
5. Inspect repository status/diff and the latest commit before editing. Continue from the actual current state.
6. Select the highest-priority open item in the bug register, then follow the execution plan. Do not ask the user to repeat requirements already stored here.
7. If the user says “Next”, continue the first incomplete task. If the user reports another bug, add it to the bug register before implementation.
8. Do not send a handover request to the user. If a necessary external action or device log is unavailable, make safe repository progress where possible and state the exact blocker only when it blocks the next verification step.

**Important limitation:** Repository instructions can make context recoverable, but cannot force a future chat session to automatically fetch files or guarantee automatic memory loading. The new session must read these files before work. No manual user-written handover message is required if the assistant follows these repository instructions.


## 6H. BUG-004 retained profile-material retry regression (2026-12-09)

A targeted source audit confirmed the intended recovery route after provisioning compensation fails: the profile registry record is retained alongside its wrapped database-key envelope and partial database, and the ordinary profile-selection path calls MasterPasswordProfileDatabaseProvisioner.open to unwrap the same profile-bound key and reopen that database. The existing fault-injection test proved preservation but did not prove that a later retry could actually reopen the retained database.

Extended the existing provisioner test so that, after injected database-open and database-delete failures preserve the database and envelope, the transient failures are cleared and provisioner.open is called with the same profile ID and correct master password. The test asserts that the returned handle belongs to the retained profile and that its wrapped key remains present.

File changed:
- test/core/master_password_profile_database_provisioner_test.dart

Commit: 09682cc51a696b9039bbab8ae5223cb17e16a71a.

Verification boundary: test source only; Flutter test has not run in this environment. This exercises the provisioner-level retry path using the in-memory database/envelope stores. It does not prove that the Android UI presents a clear retry action, that a partially-created on-disk SQLCipher database is structurally recoverable, or that the retry survives process death/device interruption. BUG-004 remains open.


## 6I. BUG-004 profile-creation failure visibility and retry action (2026-12-09)

Source audit found that the failed-create handler set its error message and then called `_load()`. A successful `_load()` clears `_error`, hiding the original creation failure and its recovery guidance. Corrected the ordering: reload the registry first, then publish the original failure and recovery note. When wrapped-key state is confirmed present, or cleanup state cannot be confirmed, the screen retains the failed profile reference and displays an explicit `Retry opening <profile>` action. The action calls the normal `_select` path, which prompts for the Master Password, recovers any pending password rotation, verifies credentials, unwraps the existing profile key and opens the same profile. It does not create a replacement profile or overwrite key material.

Files changed:
- `lib/features/profiles/presentation/profiles_screen.dart`
- `test/tooling/test_profile_database_lifecycle_regressions.py`

Commits: `ff918844678bfb5fd2cfe8351af6610ad56fe707` (UI) and `42806fcbc56befa3e8c9e833e163c766b5c4d9d0` (source-contract test).

Verification boundary: Python source-contract test added but not executed here. No Flutter widget test, analyzer, APK build or Pixel 6 Pro retry test has run. If cleanup is confirmed successful and no wrapped key remains, the profile entry is removed and no retry is offered. If cleanup state is uncertain, the profile is preserved and the retry may report a further actionable error; it must never silently delete or recreate the preserved profile. BUG-004 remains open.


## 6J. BUG-002 versioned default category catalogue (2026-12-09)

**TrackWallet exact-parity requirement added (2026-12-09):** The user clarified that the built-in categories and subcategories must be the same as TrackWallet. Exact parity means category labels, income/expense grouping, parent-child hierarchy and ordering. Public app listings establish that TrackWallet supports categories/subcategories, but do not expose the complete built-in catalogue. The current 15-root/15-child catalogue is therefore provisional, not verified parity. Do not invent additional labels or claim a match. The next implementation gate is to obtain screenshots of the user's TrackWallet category screens or a genuine TrackWallet export/backup sample, record app version and exact visible structure, then implement a versioned, idempotent migration while preserving all user data and existing transaction category references.

**Category implementation audit (2026-12-09):** `CategoriesScreen` displays only roots and immediate children; `CategoryRepository.create` permits only a top-level parent. Both category list queries sort alphabetically within kind/parent rather than storing a user-defined catalogue order. This is the confirmed My Money Manager source behaviour. Do not change nesting depth or ordering until TrackWallet's real category screens/export establish the target semantics.

**Public TrackWallet research (2026-12-09):** Official Play listing confirms category/subcategory support but publishes no full default catalogue. Public version history reports v3.1.0 drag-and-drop category/account ordering, v3.4.0 subcategory creation, v5.7.1/v5.7.8 subcategory filtering, and v6.5.0 category/subcategory conversion with budget tracking retained. These findings support auditing reorder and subcategory UX, but do not establish exact default names or current default order. No guessed catalogue is to be seeded.

**Screenshot research follow-up (2026-12-09):** Located public Google Play screenshot URLs for the exact Android package via AppFollow, plus older public marketing/editorial images showing example category labels such as Shopping, Bills, Home, Food & Drinks, Trips, Transport, Housing, Vehicle and Lifestyle. The latter are not a verified full default category tree. Preserve them as examples only; do not use them to fabricate the complete default catalogue.

**Direct visual inspection of public TrackWallet screenshots (2026-12-09):** Opened the AppRecs screenshot links for package `pw.ninthfi.myincome`. The public images visibly show Bills, Housing, Food & Drinks, Shopping, Vehicle, Lifestyle, Transport, Entertainment, Healthcare, Other, Sports, plus income labels Gifts and Salary. Visible parent-child examples include Bills/Mobile, Bills/Subscriptions, Housing/Mortgage & Rent, Shopping/Pets, Lifestyle/Sports, Vehicle/Insurance and Transport/Long distance. This evidence is non-exhaustive and includes example transactions/analytics, not a confirmed new-install default catalogue. Keep exact seed replacement evidence-gated.

## 6J. BUG-002 versioned default category catalogue (2026-12-09)

Implemented a profile-local default category catalogue in FinanceSchema:
- Bumped schema version 18 -> 19.
- Fresh profile creation inserts 15 stable-ID root categories across income and expense plus 15 expense subcategories.
- Existing profiles migrate through v18 -> v19 and receive the same catalogue.
- Each stable ID is checked before insertion. Existing rows are never renamed, unarchived, or overwritten; system entries are marked `is_system = 1`.
- Regression coverage added for fresh profile category counts and hierarchy, v18 -> v19 migration, repeat seeding without duplicates, and preservation of a renamed/archived seeded row.

Files changed:
- `lib/core/database/finance_schema.dart`
- `test/core/database/finance_schema_migration_test.dart`

Commits: `1eea46174c0d25a6b8300e11589bed5e52b0edb6` (schema), `3263a7b3a8d261f77bcf0adb1c65de2b02b617ec` (tests), `ef0a326ecef00d39e08364198257e364fc1ebbc8` (test wording).

Verification boundary: source changes and regression tests are committed but not executed. No real SQLCipher migration, app profile reopen, or device verification has run. Labels are currently canonical English strings; Gujarati/Hindi localization is not addressed by this change. BUG-002 remains open until those gates pass.


## 6K. BUG-003 manual category repository validation (2026-12-09)

Source audit found that CategoryRepository.create relied heavily on the UI for name validation and did not reject duplicate active category names. Hardened the repository boundary:
- Reject blank category IDs and names.
- Trim category names before persistence.
- Reject case-insensitive duplicate active names in the same parent tree.
- Permit the same label under a different parent or for a different income/expense kind.
- Keep subcategory parent validation: parent must exist, be active, be top-level and match category kind.

Files changed:
- `lib/features/finance/data/finance_repositories.dart`
- `test/features/finance/data/category_repository_validation_test.dart`

Commits: implementation `036d5c17858446f62da8b11f1d7df324f4220909`; tests `1ad95cd8a59b59797185af0ed38caddf975e223e`.

Verification boundary: regression tests are source-added but not executed. This does not yet prove CategoriesScreen, active profile scope, SQLCipher persistence, category selection in transaction entry, or device relaunch. BUG-003 remains open.


## 6L. BUG-005 bank account repository validation (2026-12-09)

Source audit found that AccountRepository.create checked currency and non-empty name but left account type validation to the SQLite CHECK constraint, did not reject a blank ID, and persisted surrounding whitespace in IDs/names. Hardened the repository boundary:
- Reject blank account IDs and names, then trim both before persistence.
- Validate account type against the schema's supported values: bank, cash, savings, credit, other.
- Retain strict uppercase three-letter currency validation and optional four-digit suffix validation.
- Preserve signed opening balances because the current schema and credit-account semantics do not establish a universal non-negative rule.

Files changed:
- `lib/features/finance/data/finance_repositories.dart`
- `test/features/finance/data/account_repository_validation_test.dart`

Commits: implementation `420a2e5613ff930cc2df102427d87a4ec5293108`; tests `357e440fc564fb6b1fa9c5a93c9396a8fdc8ceb8`.

Verification boundary: tests are source-added only and have not run. No AccountsScreen widget test, SQLCipher persistence, transaction selector or device test has run. BUG-005 remains open.

2026-12-09 UI audit found both account creation dialogs did not expose the full repository-supported type set. AccountsScreen now offers `bank`, `cash`, `savings`, `credit`, and `other`; transaction quick-add now also offers all five. Commits: `48a455c65dd308478521b967956e392d8e53f9b6`, `3aaf104cbb32eb4ea90fd345143ecf1a4bb18807`. A source-contract guard was added in `test/tooling/test_account_currency_creation_and_balance_display.py` (commit `b06553fbc1ff7281efde93476e97bfa9b0ab9214`), not executed. This closes the source-level choice mismatch only, not BUG-005.
 (2026-12-09)

A source audit found that profile creation closed every active SQLCipher handle before the provisioner checked the supplied Master Password. A mistyped password could therefore disrupt the currently open profile despite creation failing.

Implemented in `lib/features/profiles/presentation/profiles_screen.dart`: verify the supplied password through the shared credential service before password-rotation recovery, `databaseSession.closeAll()`, or registry creation. The provisioner independently verifies again before wrapping a new database key.

Added `test_profile_create_verifies_master_password_before_any_mutation` to `test/tooling/test_profile_database_lifecycle_regressions.py`. It asserts verification precedes recovery, active database closure and registry creation.

**Verification boundary:** source change and guard are committed, but neither the Python guard nor Flutter tests/analyzer/build have been run in this environment. BUG-004 remains open pending actual execution and wrong-password runtime verification.

## 7. Active milestone rule

M210 remains the active milestone. The user-reported P0/P1 core-workflow defects are now explicit release-blocking acceptance gates and must be tracked within the current execution programme before the app is represented as usable. Continue the existing M210 restore durability audit in parallel only where it does not displace reproduction and repair of core user workflows. Do not declare M210 complete while its restore gates or these newly added core-workflow release gates remain open. Do not start M211.

## 8. New-chat resume instructions (repository-backed)

At the start of any new chat or work session:
1. Identify repository `hirenmodi1008/MyMoneyManager` and branch `m210-native-fault-injection-foundation`.
2. Read `PROJECT_MASTER_PLAN.md` in full.
3. Read `docs/M210_EXECUTION_PLAN.md` and `docs/BUG_REGISTER.md` in full.
4. Inspect the current branch HEAD, PR #1 status and latest CI/Codemagic run for that exact commit. Do not trust stale IDs or prior build results.
5. Inspect repository status/diff and the latest commit before editing. Continue from the actual current state.
6. Select the highest-priority open item in the bug register, then follow the execution plan. Do not ask the user to repeat requirements already stored here.
7. If the user says “Next”, continue the first incomplete task. If the user reports another bug, add it to the bug register before implementation.
8. Do not send a handover request to the user. If a necessary external action or device log is unavailable, make safe repository progress where possible and state the exact blocker only when it blocks the next verification step.

**Important limitation:** Repository instructions can make context recoverable, but cannot force a future chat session to automatically fetch files or guarantee automatic memory loading. The new session must read these files before work. No manual user-written handover message is required if the assistant follows these repository instructions.


## 6H. BUG-004 retained profile-material retry regression (2026-12-09)

A targeted source audit confirmed the intended recovery route after provisioning compensation fails: the profile registry record is retained alongside its wrapped database-key envelope and partial database, and the ordinary profile-selection path calls MasterPasswordProfileDatabaseProvisioner.open to unwrap the same profile-bound key and reopen that database. The existing fault-injection test proved preservation but did not prove that a later retry could actually reopen the retained database.

Extended the existing provisioner test so that, after injected database-open and database-delete failures preserve the database and envelope, the transient failures are cleared and provisioner.open is called with the same profile ID and correct master password. The test asserts that the returned handle belongs to the retained profile and that its wrapped key remains present.

File changed:
- test/core/master_password_profile_database_provisioner_test.dart

Commit: 09682cc51a696b9039bbab8ae5223cb17e16a71a.

Verification boundary: test source only; Flutter test has not run in this environment. This exercises the provisioner-level retry path using the in-memory database/envelope stores. It does not prove that the Android UI presents a clear retry action, that a partially-created on-disk SQLCipher database is structurally recoverable, or that the retry survives process death/device interruption. BUG-004 remains open.


## 6I. BUG-004 profile-creation failure visibility and retry action (2026-12-09)

Source audit found that the failed-create handler set its error message and then called `_load()`. A successful `_load()` clears `_error`, hiding the original creation failure and its recovery guidance. Corrected the ordering: reload the registry first, then publish the original failure and recovery note. When wrapped-key state is confirmed present, or cleanup state cannot be confirmed, the screen retains the failed profile reference and displays an explicit `Retry opening <profile>` action. The action calls the normal `_select` path, which prompts for the Master Password, recovers any pending password rotation, verifies credentials, unwraps the existing profile key and opens the same profile. It does not create a replacement profile or overwrite key material.

Files changed:
- `lib/features/profiles/presentation/profiles_screen.dart`
- `test/tooling/test_profile_database_lifecycle_regressions.py`

Commits: `ff918844678bfb5fd2cfe8351af6610ad56fe707` (UI) and `42806fcbc56befa3e8c9e833e163c766b5c4d9d0` (source-contract test).

Verification boundary: Python source-contract test added but not executed here. No Flutter widget test, analyzer, APK build or Pixel 6 Pro retry test has run. If cleanup is confirmed successful and no wrapped key remains, the profile entry is removed and no retry is offered. If cleanup state is uncertain, the profile is preserved and the retry may report a further actionable error; it must never silently delete or recreate the preserved profile. BUG-004 remains open.


## 6J. BUG-002 versioned default category catalogue (2026-12-09)

**TrackWallet exact-parity requirement added (2026-12-09):** The user clarified that the built-in categories and subcategories must be the same as TrackWallet. Exact parity means category labels, income/expense grouping, parent-child hierarchy and ordering. Public app listings establish that TrackWallet supports categories/subcategories, but do not expose the complete built-in catalogue. The current 15-root/15-child catalogue is therefore provisional, not verified parity. Do not invent additional labels or claim a match. The next implementation gate is to obtain screenshots of the user's TrackWallet category screens or a genuine TrackWallet export/backup sample, record app version and exact visible structure, then implement a versioned, idempotent migration while preserving all user data and existing transaction category references.

**Category implementation audit (2026-12-09):** `CategoriesScreen` displays only roots and immediate children; `CategoryRepository.create` permits only a top-level parent. Both category list queries sort alphabetically within kind/parent rather than storing a user-defined catalogue order. This is the confirmed My Money Manager source behaviour. Do not change nesting depth or ordering until TrackWallet's real category screens/export establish the target semantics.

**Public TrackWallet research (2026-12-09):** Official Play listing confirms category/subcategory support but publishes no full default catalogue. Public version history reports v3.1.0 drag-and-drop category/account ordering, v3.4.0 subcategory creation, v5.7.1/v5.7.8 subcategory filtering, and v6.5.0 category/subcategory conversion with budget tracking retained. These findings support auditing reorder and subcategory UX, but do not establish exact default names or current default order. No guessed catalogue is to be seeded.

**Screenshot research follow-up (2026-12-09):** Located public Google Play screenshot URLs for the exact Android package via AppFollow, plus older public marketing/editorial images showing example category labels such as Shopping, Bills, Home, Food & Drinks, Trips, Transport, Housing, Vehicle and Lifestyle. The latter are not a verified full default category tree. Preserve them as examples only; do not use them to fabricate the complete default catalogue.

**Direct visual inspection of public TrackWallet screenshots (2026-12-09):** Opened the AppRecs screenshot links for package `pw.ninthfi.myincome`. The public images visibly show Bills, Housing, Food & Drinks, Shopping, Vehicle, Lifestyle, Transport, Entertainment, Healthcare, Other, Sports, plus income labels Gifts and Salary. Visible parent-child examples include Bills/Mobile, Bills/Subscriptions, Housing/Mortgage & Rent, Shopping/Pets, Lifestyle/Sports, Vehicle/Insurance and Transport/Long distance. This evidence is non-exhaustive and includes example transactions/analytics, not a confirmed new-install default catalogue. Keep exact seed replacement evidence-gated.

## 6J. BUG-002 versioned default category catalogue (2026-12-09)

Implemented a profile-local default category catalogue in FinanceSchema:
- Bumped schema version 18 -> 19.
- Fresh profile creation inserts 15 stable-ID root categories across income and expense plus 15 expense subcategories.
- Existing profiles migrate through v18 -> v19 and receive the same catalogue.
- Each stable ID is checked before insertion. Existing rows are never renamed, unarchived, or overwritten; system entries are marked `is_system = 1`.
- Regression coverage added for fresh profile category counts and hierarchy, v18 -> v19 migration, repeat seeding without duplicates, and preservation of a renamed/archived seeded row.

Files changed:
- `lib/core/database/finance_schema.dart`
- `test/core/database/finance_schema_migration_test.dart`

Commits: `1eea46174c0d25a6b8300e11589bed5e52b0edb6` (schema), `3263a7b3a8d261f77bcf0adb1c65de2b02b617ec` (tests), `ef0a326ecef00d39e08364198257e364fc1ebbc8` (test wording).

Verification boundary: source changes and regression tests are committed but not executed. No real SQLCipher migration, app profile reopen, or device verification has run. Labels are currently canonical English strings; Gujarati/Hindi localization is not addressed by this change. BUG-002 remains open until those gates pass.


## 6K. BUG-003 manual category repository validation (2026-12-09)

Source audit found that CategoryRepository.create relied heavily on the UI for name validation and did not reject duplicate active category names. Hardened the repository boundary:
- Reject blank category IDs and names.
- Trim category names before persistence.
- Reject case-insensitive duplicate active names in the same parent tree.
- Permit the same label under a different parent or for a different income/expense kind.
- Keep subcategory parent validation: parent must exist, be active, be top-level and match category kind.

Files changed:
- `lib/features/finance/data/finance_repositories.dart`
- `test/features/finance/data/category_repository_validation_test.dart`

Commits: implementation `036d5c17858446f62da8b11f1d7df324f4220909`; tests `1ad95cd8a59b59797185af0ed38caddf975e223e`.

Verification boundary: regression tests are source-added but not executed. This does not yet prove CategoriesScreen, active profile scope, SQLCipher persistence, category selection in transaction entry, or device relaunch. BUG-003 remains open.


## 6L. BUG-005 bank account repository validation (2026-12-09)

Source audit found that AccountRepository.create checked currency and non-empty name but left account type validation to the SQLite CHECK constraint, did not reject a blank ID, and persisted surrounding whitespace in IDs/names. Hardened the repository boundary:
- Reject blank account IDs and names, then trim both before persistence.
- Validate account type against the schema's supported values: bank, cash, savings, credit, other.
- Retain strict uppercase three-letter currency validation and optional four-digit suffix validation.
- Preserve signed opening balances because the current schema and credit-account semantics do not establish a universal non-negative rule.

Files changed:
- `lib/features/finance/data/finance_repositories.dart`
- `test/features/finance/data/account_repository_validation_test.dart`

Commits: implementation `420a2e5613ff930cc2df102427d87a4ec5293108`; tests `357e440fc564fb6b1fa9c5a93c9396a8fdc8ceb8`.

Verification boundary: tests are source-added only and have not run. No AccountsScreen widget test, SQLCipher persistence, transaction selector or device test has run. BUG-005 remains open.

2026-12-09 UI audit found both account creation dialogs did not expose the full repository-supported type set. AccountsScreen now offers `bank`, `cash`, `savings`, `credit`, and `other`; transaction quick-add now also offers all five. Commits: `48a455c65dd308478521b967956e392d8e53f9b6`, `3aaf104cbb32eb4ea90fd345143ecf1a4bb18807`. A source-contract guard was added in `test/tooling/test_account_currency_creation_and_balance_display.py` (commit `b06553fbc1ff7281efde93476e97bfa9b0ab9214`), not executed. This closes the source-level choice mismatch only, not BUG-005.


## 6M. BUG-012 existing profile schema migration callback (2026-12-09)

Source inspection found that `_openAndRegister()` opened existing encrypted profile databases with `version: schemaVersion` but omitted `onUpgrade`, while `createEmpty()` correctly wired the migration callback. The schema is version 19 and its v18-to-v19 migration seeds default categories. The package API documents that schema version changes are applied through `onUpgrade`.

Implemented:
- Added `onUpgrade: (database, oldVersion, newVersion) => FinanceSchema.migrate(database, oldVersion, newVersion)` to the existing-profile open path.
- Added a source-contract regression test at `test/core/database/sqlcipher_profile_database_factory_migration_contract_test.dart`.

Commits:
- Source fix: `196bfb7ad51186910f941e4866f08c3a5d183383`.
- Regression guard: `c102c6483072802441e057cb5bc5edec8b9f2b16`.

Verification boundary: the test has not been executed. A real encrypted v18-to-v19 database migration, preservation of transactions and user-edited categories, and Android/iOS reopen tests remain required. Do not mark BUG-012 tested or closed yet.


## 6N. Codemagic syntax blocker repair (updated 2026-12-10)

Codemagic build #28 reached Flutter 3.38.5 / Dart 3.10.4 and passed native restore filesystem checks, 9 native lock identity tests, and 16 iOS journal host tests. It failed at Dart parsing before Flutter analyze, Flutter tests, Android Gradle tests or platform builds.

The source inspection identified two issues in `finance_repositories.dart`: an invalid four-digit suffix RegExp and a 10,309-line repeated tail containing duplicate repository classes. Commit `5d6da25cc203b11c29ca8aa0513f5036b07d5406` retained the first complete 2,097-line file, removed the repeated tail, and corrected the RegExp. Source structure checks now find one declaration each for the five repository classes and no orphan duplicate tail.

Next gate: rerun Codemagic `my-money-manager-cloud-build` on the current M210 branch. The previous formatter reported 15 changed Dart files. Review formatter changes, then continue analyzer, Flutter tests, Android Gradle tests, APK and iOS Simulator artifact checks. No test or build is considered passed on this repair commit until fresh evidence is available.

## 6O. Full diagnostic aggregation and prevention-first verification (2026-12-10)

The user correctly identified that repeated build attempts were exposing one error at a time. The 2026-12-10 Codemagic run failed the formatting gate; because the previous script exited immediately, Flutter analyzer and Flutter tests did not run. That was not a complete code audit and should not have led to another user-requested build attempt.

Implemented in `scripts/verify_flutter.sh`:
- Native restore host tests, native lock contract tests, and Swift journal host tests are attempted independently.
- Dart formatting, full-project Flutter analyzer, and the complete Flutter test suite are each attempted even if another independent check fails.
- Every check prints its own PASS/FAIL and exit code.
- Platform builds remain blocked until every pre-build check passes.
- Dependency resolution remains a prerequisite; if it fails, later Dart/Flutter checks cannot be meaningfully run.

Commits:
- Aggregated verification checks: `f5d28ada757c460ead91525d8f7d4e8936bfe319`.
- Correct strict-shell-safe error handling in the aggregator: `881680f072d18b83675888f258fb246e5cb15440`.

Required next work before asking for any build:
1. Run shell syntax validation and a controlled failure-injection test proving later independent checks still run after an earlier failure.
2. Review all production Dart sources and test coverage, not just the latest log's first error. Inspect the 17 files identified by the last formatter run and review every formatting diff before committing formatting changes.
3. Run full formatting, analyzer and complete Flutter tests; collect all failures from one run, then fix all findings by root cause.
4. Review native Android/iOS source and Gradle/Xcode configurations, execute native tests, and add regression tests for every fix.
5. Run integration and lifecycle tests for onboarding/Master Password, profiles and data isolation, category/account/transaction workflows, migration, backup/restore, and failure recovery.
6. Only after all checks pass, run Android and iOS simulator builds. Verify artifacts and record exact commit, toolchain, logs, tests and device status.

Do not tell the user to start another build while known source checks or required tests remain outstanding. Do not claim the entire codebase is audited or complete until the audit inventory and test evidence are recorded. Keep M210 active; PR #1 remains open, draft and unmerged.

## 6P. Broaden pre-build regression coverage (2026-12-10)

Further review of the existing verification script and repository test inventory found that CI ran only `tools/test_native_lock_identity_contract.py`; it did not discover the larger Python source-contract/regression suites under `test/tooling` and `tools`. Existing milestone guards cover finance, restore, migration, native scaffolding, and project-level requirements, so omitting them left a significant gap before platform builds.

Implemented in commit `24d5bc678d093b327fd8899e5700286234e26fa0`:
- Discover and run all `test/tooling/test_*.py` tests with unittest.
- Discover and run all `tools/test_*.py` contracts with unittest.
- Enforce `flutter analyze --fatal-infos`, consistent with existing release-gate test expectations.
- Check shell syntax for each CI/test shell script individually.
- Run the new failure-injection regression for the CI check aggregator.

The aggregator helper and failure-injection test were added in commits `16a98ea0741abf37a8f07ef0a774679de6de27fa` and `a06e1d4292bc7b6ca7f9242079e91aad8967dae0`; the verification script integrates them in `7e40c2cd82c8487da73b6d06c600ee5c7b84c4a0`, with the variable/invocation correction in `6c1e2649bbbd6e92cede64f7a10a723733d4e156`.

Local isolated validation of the exact helper and failure-injection test logic passed: both injected failures were reported, the independent middle check still ran, and failure state remained set. This is not a full repository or Codemagic result. The full verification script, newly added Python suites, Dart format, Flutter analyzer/tests and native tests remain unexecuted on the current branch. GitHub Actions did not create a run for the latest commit at the time of inspection; do not infer a pass.

Next: obtain one hosted run when the runner is available, collect all aggregated diagnostics, fix every source/test failure, rerun all suites, then permit Android/iOS builds only after the full gate passes. Keep M210 active and PR #1 open/draft/unmerged.

## 6Q. Fix stale schema-version audit contract (2026-12-10)

Reviewing the newly included Python regression suite exposed a stale assertion in `test/tooling/test_milestone_200_full_project_audit.py`: it expected `FinanceSchema.version == 18`, although the current schema is v19. The historical v17→v18 threshold migration remains valid, but current schema verification must cover v18→v19 default-category seeding and the v19→v19 no-op path.

Committed `7bfc76a360619f9cb2b570e60cd64903fcf5918a`:
- Updated current schema assertion to v19.
- Added source guard for the v18→v19 category seeding migration.
- Updated Dart migration contract checks for v17→v18, v18→v19, and v19→v19.

The production migration and existing Dart tests were inspected to ensure the updated assertions match the actual implementation. The Python test itself has not yet executed. The latest GitHub Actions run for this commit again shows the formatting job completing as failure with `runner_id: 0` and an empty steps array; Android is queued and iOS remains queued. No Flutter/Dart command has started, so this is not evidence of a source-code failure or pass. Hosted execution remains blocked by runner allocation. Continue auditing for stale contracts while preserving all regression checks; do not skip tests to obtain a green build.

## 6R. Fix second stale schema-v18 test guard (2026-12-10)

A broader targeted scan of schema-alignment contracts found another stale v18 expectation in `test/tooling/test_notification_schema_test_alignment.py`. It required the Dart migration test to report v18 as current and searched for `static const version = 18`, despite the production schema being v19.

Committed `00c72342bbf7553cf6afa7e5056724e0d8490361` to update the test name and assertions to v19. Recorded as BUG-017 in the bug register. This is a source-level correction only; the Python suite remains unexecuted until a hosted runner starts.

## 6S. Fix three additional stale schema-v18 contracts (2026-12-10)

A broader scan of the 194 Python test files identified three further tests incorrectly asserting v18 as the current schema:
- `test_milestone_197_budget_threshold_notifications.py`: renamed the current-schema test and updated the expected version to 19.
- `test_milestone_198_configurable_budget_thresholds.py`: updated the current-schema test name and expected version to 19. The historical v17 preference migration assertions remain unchanged.
- `test_notification_schema_v10_sqlite_migration.py`: updated the current-schema assertion to v19 while retaining the historical v10 migration assertion.

Source commits: `448cce3f0ef7540d474524d8ad46f7ef1d0685f5`, `b1774c74aea91e11d688e323b49a10e34909148e`, and `68986645fe32065430152e7776578f78cbcc8f39`. Recorded as BUG-018. These corrections have not yet been executed; do not infer tests pass from source inspection.



## 6T. Cross-chat continuation checkpoint and current next action (2026-12-10)

This section supersedes older "next action" notes above wherever they conflict. It is the resume point for every new chat. Read this checkpoint, the complete permanent master plan, and the bug register before doing more work. Do not restart the queue at BUG-001 merely because a new chat has started.

### Repository and PR state checked for this checkpoint

- Repository: `hirenmodi1008/MyMoneyManager`.
- Active branch: `m210-native-fault-injection-foundation`.
- PR #1: Open, Draft, Unmerged. Keep it that way; do not merge or close without explicit approval.
- Source baseline inspected before this documentation-only synchronization: `7d8fcc3df05cbcf2148907d3a575a6bc71304ef4`.
- The documentation updates themselves are separate documentation-only commits. They do not represent source fixes or test results.

### Permanent CI/build platform rule

- **GitHub Actions must not be used, enabled, manually dispatched, re-run, or treated as the build platform.** The user has explicitly prohibited its use because of the payment/billing constraint. Do not trigger Actions while continuing this project.
- Use the existing Codemagic workflow as the intended hosted Flutter/Android/iOS verification route, subject to the user's available build minutes and deliberate authorization. Do not start a costly full build merely to discover a known first failure.
- A repository documentation commit is not a test, build, or verification pass. Do not infer anything from GitHub Actions status.

### Last completed source-audit/fix sequence

The last recorded implementation slice is journal-prefix integrity enforcement, not the password field:
1. Native durable journal reader requires the exact initial empty `prepared` snapshot and validates every adjacent transition.
2. Journal append paths enforce the exact permitted successor, not just matching IDs or non-decreasing operation counts.
3. Crash/readiness reconciliation validates complete prefix and transition history.
4. Native exclusive journal creation rejects any non-initial first snapshot.
5. The previously unaudited `FileCompensationTransactionJournalStore` was located; its create, append and read paths were brought under the same initial-state and successor validation rules.
6. Regression tests were authored for prefix truncation, partial tails, duplicate/skipped/reordered records, invalid states, valid forward/rollback paths and manual-review preservation.

Relevant latest source commit group is recorded in BUG-019 and the permanent master plan. These are source changes and authored tests only. **No latest Flutter/Dart test, analyzer, Android/iOS native test, APK, iOS Simulator build or device interruption pass is established.**

### Current next engineering task

Continue M210's primary restore-safety work from the native bridge audit:
1. Specify one shared whole-receipts-directory transaction state machine, including lock scope, no-replace promotion, descriptor-relative/no-follow traversal, identity checks, parent-directory durability, interruption inspection and restart recovery.
2. Implement matching Android and iOS production adapters and inject failures at every operation boundary into the exact production-shared coordinators.
3. Verify rollback/recovery outcomes and ensure the native transaction cannot be called from production Flutter paths until all gates pass.
4. Keep canonical database/receipt replacement, automatic rollback, profile unlock and recovery-artifact deletion disabled until the full contract is implemented and independently verified.

### User-reported app defects remain open; do not lose or restart them

The permanent queue remains in `docs/BUG_REGISTER.md`: BUG-001 through BUG-018 plus BUG-019. In particular, BUG-001 password erase/retype, BUG-004 profile lifecycle, BUG-006 app-wide smoke-test inventory, BUG-002 exact TrackWallet category parity, BUG-003 manual categories, BUG-005 bank accounts and BUG-007 integrated finance workflow have not been device-verified. BUG-002 exact catalogue must not be guessed; obtain real TrackWallet category screenshots/export or equivalent source evidence. Keep every previous reproduction detail and evidence status.

### Verification and build gate

- The verification aggregator and broad Python test discovery were source-updated; stale schema-v18 assertions were corrected in BUG-016 through BUG-018. These suites have not been executed on the current source baseline.
- Before any full build, inspect current Codemagic workflow/build history and available user minutes; run independent static/source checks and focused diagnostics first. Collect all failures, fix them in coherent batches, then run one full approved Codemagic verification.
- Android build must include Gradle/JUnit tests before APK creation. iOS must include Swift host tests and Simulator build. Record exact commit, toolchain, logs, artifact hashes and device status.
- Never mark a bug CLOSED from source presence alone. Record TESTED only with the exact test command/result and DEVICE VERIFIED only with actual device evidence.
- No M211 until M210's full requirements and release gates are complete.


## 6U. M210 whole receipts-directory transaction design review (2026-12-10)

- Re-read the existing Milestone 38/39/42 contracts, the current typed Dart transaction contract/audit, Android Kotlin bridge, Android C++ inspector core/JNI, iOS Swift bridge, selected-generation staging adapter and current contract tests.
- Added `docs/M210_RECEIPTS_DIRECTORY_TRANSACTION_STATE_MACHINE.md` with an explicit three-entry model: canonical directory C, preserved original O, selected staged directory S; journal-before-mutation ordering; no-replace directory rename; parent-directory sync after each rename; identity verification; crash matrix; separate rollback state machine; and production-shared fault-injection requirements.
- Identified a model gap to resolve before native implementation: the current Dart inspection object reports only original and selected entry kinds. The real transaction has C/O/S, so the contract must report all three entry kinds and identities to classify interruption states without guessing.
- Confirmed Android C++ already contains reusable multi-component descriptor-relative traversal and dual-parent filesystem-device comparison helpers. Its JNI surface is still read-only. Android/iOS receipt-tree enumeration remains path-based; both bridges still expose file-level promotion only.
- Existing native profile locks can be retained across method calls, but no production coordinator currently owns/enforces the complete lock-held directory transaction.
- No source implementation or tests were changed in this pass. No Flutter, Kotlin, C++, Swift, Android/iOS build, Codemagic or device tests were run.
- **Next exact task:** update the typed Dart inspection contract and its tests to represent C/O/S with identities and explicit crash states; keep it read-only and keep every execution capability false. Then implement and test the platform adapters independently.


## 6V. BUG-020 read-only C/O/S inspection contract update (2026-12-10)

- Expanded `NativeReceiptsDirectoryTransactionInspection` from a two-entry shape to explicit canonical (C), original-preserved (O), and selected-staged (S) evidence.
- Added entry kind plus device/inode identity for each entry; canonical/staging parent device/inode identity; same-filesystem proof; descriptor-relative no-follow status; and full descriptor revalidation evidence.
- Added physical layout classification for initial-ready, original-preserved, selected-installed, unsafe/unknown and unavailable. Only a fully evidenced initial-ready layout can be considered a preflight candidate. Inspection remains read-only and grants no retry, overwrite, rollback or deletion permission.
- Added regression cases for initial, post-preserve, post-promote, missing/unsafe entry, symlink, cross-filesystem, unpinned descriptor, missing identity, aliased directories and unavailable backend.
- Commits: contract `32a433e`, tests `ee7ab7e`, unavailable-state correction `8fd3144`.
- **Verification:** Tests have NOT been executed. No Flutter format/analyzer, native adapter, Android/iOS build, Codemagic or device test is claimed. All execution capability flags remain false.
- **Next exact task:** implement the Android production-shared directory transaction coordinator and JNI adapter using the existing C++ descriptor-relative traversal primitives, with injected operation failures and host tests. Keep the Flutter/native method channel unexposed to installation execution until both Android and iOS implementations independently pass.


## 6W. BUG-020 C++ coordinator core and host test integration (2026-12-10)

- Added `android/app/src/main/cpp/restore_receipts_directory_transaction_core.h`: a C++ state-machine coordinator behind an injected `Operations` interface. Corrected its journal phases to the existing project protocol: one `installSelectedReceipts` in-flight intent (snapshot 6), C→O preservation, S→C installation, then one completion snapshot (snapshot 7). The two renames are one journal operation, not separate preserve/promote operations.
- The coordinator requires canonical and staging parent device/inode identities to remain identical across all inspection points. It checks old/selected directory identities at each transition, pins both parent device/inode identities, validates canonical lowercase UUIDv4 profile binding, rejects O aliasing C, requires full-tree-safe inspection evidence, and fails closed on unexpected state.
- Safety refinements: failed journal append does not trigger another journal append (avoids writing after a potentially torn tail) and retains the lock; ambiguous rename failure is treated as possible mutation; manual-review journal failure retains the lock; failed unlock never reports installation success.
- Added `tools/native_inspector_host_tests/restore_receipts_directory_transaction_core_test.cpp` with injected failures for rename, parent sync, journal append, manual-review journal, parent identity substitution, lock release, invalid generated names and profile UUID/name aliasing. Added it to `run_host_tests.sh`.
- **Boundary:** This is a shared coordinator core and fake-operations host harness only. It is not yet wired to JNI/Kotlin, has no production filesystem operations implementation, and has not mutated any directory. No tests were executed. No Android/iOS build or device test is claimed.
- **Android adapter source audit:** canonical C is under `Context.filesDir/private_receipts/<profile UUID>`; S is under `Context.noBackupFilesDir/restore_staging`; O is a generated sibling of C. Both parent devices must be compared, never assumed equal. The existing Kotlin `FileLock` is the single profile lock and JNI must validate its duplicated held descriptor, not acquire a second lock. Existing journal protocol requires one install intent and one completion record. Full design: `docs/M210_ANDROID_RECEIPTS_DIRECTORY_JNI_ADAPTER_DESIGN.md`.
- Android Bionic lists `renameat2` as API 30. The app's `minSdk` is `flutter.minSdkVersion`, so the effective minimum API remains to be resolved from the selected Flutter toolchain. Adapter must runtime-resolve the symbol and fail closed if unavailable; no rename fallback.
- **Next exact task:** implement the private Android JNI `Operations` adapter with trusted Context roots, pinned descriptors, descriptor-relative no-follow C/O/S inspection, the existing held Kotlin lock, exact Kotlin durable-journal append callbacks, atomic `renameat2(RENAME_NOREPLACE)`, and parent fsync. Add injected native syscall failure coverage. If required OS primitive is unavailable, return unavailable and keep restore disabled.

- **Additional fail-closed gates:** canonical lowercase UUIDv4 validation, O-vs-C name collision rejection, and explicit `all_tree_entries_safe` evidence on initial and post-rename inspections. Tests added, not executed.


## 6X. Android read-only C/O/S JNI entry probe (2026-12-10)

- Added private `nativeInspectReceiptsDirectoryEntries` in `android/app/src/main/cpp/restore_fs_inspector.cpp` and private unused Kotlin wrapper in `MainActivity.kt`.
- It derives fixed `filesDir/private_receipts` and `noBackupFilesDir/restore_staging` roots from Context, validates UUIDv4 and generated names, observes C/O/S as missing/directory/other/symlink/unknown using `fstatat(AT_SYMLINK_NOFOLLOW)`, and opens directory entries with `openat(O_NOFOLLOW)` to compare opened/named identities.
- It compares canonical/staging parent device IDs, revalidates the fixed parent namespace edges and C/O/S observations, and returns a fixed 22-slot read-only evidence array.
- **Critical limitation:** the full recursive tree-safety evidence slot is hard-coded false. This probe cannot satisfy `all_tree_entries_safe` and cannot authorize installation. It does not append a journal, acquire/release a lock, rename, delete, rollback, or unlock.
- Not exposed on MethodChannel. No JNI/Kotlin build or device run; no test execution. Do not claim compile success.
- **Next:** add host-testable entry-classification/revalidation helpers and tests, then implement full recursive no-follow tree inspection before any mutation adapter work.

 
## 6Y. Host-testable C/O/S entry evidence primitives (2026-12-10)

- Extracted POSIX entry classification and identity rules into `restore_receipts_entry_inspection_core.h`, a JNI-independent header shared by Android inspection and host tests.
- `ReadDirectoryEntryAt` now uses the shared classifier for missing, directory, symlink and other entries, and the shared opened-directory versus no-follow named-entry identity check.
- Added host cases for all four entry classes, stable/missing observations, replacement inode, mode change, opened descriptor identity mismatch, named-entry identity mismatch and non-directory rejection.
- Added the focused test to `tools/native_inspector_host_tests/run_host_tests.sh`.
- **Verification:** A standalone temporary C++17 host smoke harness compiled the extracted helper logic with `-Wall -Wextra -Werror`; all three focused groups passed: entry classification, observation/identity change detection, and opened-descriptor/named-edge revalidation. This was not execution of the committed repository test file or complete host runner. No JNI compile, Android Gradle test, Flutter test, APK build or device test has been executed. Recursive receipt-tree inspection remains unimplemented and full-tree-safe evidence remains false. No mutation capability was added.
- **Next:** review helper integration for Android/Bionic compatibility, execute the focused host test when a local C++17 toolchain is available, then extend the same descriptor-relative no-follow pattern to recursive tree enumeration with explicit depth/entry limits and race revalidation.

 
## 6Z. Bounded recursive no-follow receipt-tree inspection (2026-12-10)

- Added a JNI-independent POSIX tree inspector. It opens the generation root and every child directory/file relative to an already-open parent descriptor with `O_NOFOLLOW`, verifies opened descriptors against no-follow named-entry identities, and revalidates parent directory snapshots after processing descendants.
- Regular files and directories are accepted. Symlinks, sockets, FIFOs, devices and other special entries fail closed. Missing C/O/S generations remain representable for crash-state classification.
- Added explicit maximum recursion depth (32) and observed-entry budget (100,000). Exceeding a limit fails closed. Directory snapshots are sorted and compared before/after recursion to detect insertions, removals and identity/mode substitutions. Snapshot passes use a fresh `openat(directory_fd, ".", ...)` file description; using `dup()` would share the directory stream offset and invalidate the second-pass comparison. Regular-file opens include `O_NONBLOCK` so a concurrent substitution with a FIFO cannot hang the inspector before its type/identity recheck.
- Added host integration cases for nested regular files/directories, symlink rejection, special-file rejection, entry-budget exhaustion and missing generation.
- Wired the read-only JNI C/O/S probe to inspect all three trees; result slot 21 is set true only if each present generation passes recursive inspection. No mutation, journal write, lock operation or MethodChannel exposure was added.
- **Verification boundary:** Source and host tests authored; committed host test and runner have not been executed. A source review caught and corrected a shared-directory-offset issue in the two-pass snapshot logic before verification. No Android NDK/JNI compile, Gradle test, Flutter test, APK, iOS build or device test is claimed. Recursive inspection is structural only; it does not validate receipt file formats, hashes, database consistency or application-level semantics. Keep installation disabled until all build, race/fault-injection and platform gates pass.
- **Next:** run the committed focused and complete native host suites using the approved non-Actions environment; fix all compile/runtime findings, then add syscall-level race/fault injection against this same production-shared inspector.


## 6AA. Recursive inspector opened-descriptor type invariant (2026-12-10)

- Source review identified that recursive directory traversal verified the named no-follow entry was a directory and matched the opened descriptor's device/inode, but did not explicitly assert the opened descriptor's own `fstat().st_mode` was a directory.
- Hardened both generation-root and nested-child acceptance with explicit `S_ISDIR(opened.st_mode)` checks. This makes the descriptor-type invariant directly enforced rather than relying on inode identity to imply it.
- Updated BUG-023 with the finding, source change and verification boundary.
- **Verification:** Source change only. No host test or full native runner execution, no Android NDK/JNI or Gradle build, no Flutter test/build, no iOS build and no device validation. No mutation API or rollback path added.
- **Next exact task:** add deterministic syscall-level fault/race injection around the production-shared recursive inspector. Cover failures from `fstatat`, `openat`, `fstat`, directory stream creation/read/close, disappearance between snapshot and open, file substitution with symlink/FIFO, nested-directory replacement, and changes between snapshots. Then run focused and full native host suites on an approved non-GitHub-Actions host. Keep M210 active and all receipt installation/mutation disabled.


## 6AB. Recursive inspector syscall injection seam (2026-12-10)

- Added a narrow `Syscalls` function table to `restore_receipts_tree_inspection_core.h`. The default table uses POSIX implementations; the same production-shared inspector can now receive deterministic test overrides for `openat`, `fstatat`, `fstat`, `fdopendir`, `readdir`, `closedir` and `close`.
- Routed inspector operations, including descriptor/stream cleanup calls, through the seam. Added initial host cases for injected root `openat` EACCES and root `fstatat` EIO failures.
- **Scope is deliberately incomplete:** no nested-stage injection, stream-read failure, namespace race, between-snapshot mutation or close-failure assertion has been added yet. Close return values are not yet promoted to an independent failure condition. These cases remain mandatory before claiming syscall-level fault coverage.
- **Verification:** source and test additions only. No C++ compilation or test execution, no Android NDK/JNI or Gradle build, no Flutter tests/builds, no iOS build and no device validation. Do not claim tests pass. No filesystem mutation/restore capability exposed.
- **Next exact task:** finish deterministic fault/race injection on the same inspector for nested open/stat, stream errors, disappearing entries, symlink/FIFO substitution, nested directory replacement, before/after snapshot additions/removals and cleanup failures. Then run focused and full native host tests on an approved non-GitHub-Actions environment.


## 6AC. Nested syscall fault injection and namespace race cases (2026-12-10)

- Expanded the production-shared recursive inspector host test seam coverage with injected nested directory `openat` EACCES, nested `fstatat` EIO and nested descriptor `fstat` EIO.
- Added directory-stream `readdir` EIO and `closedir` EIO cases, plus descriptor-close EIO. Inspector now fails closed on nonzero close results for directory streams, regular files, child directories and the root descriptor.
- Added deterministic race tests that replace a regular receipt with a FIFO immediately before its no-follow nonblocking open, and rename/replace a nested directory before its final named-entry identity revalidation. Both are expected to be rejected.
- **Remaining gaps:** explicit entry disappearance between snapshot/open, symlink substitution race, added/removed entry between snapshots, `fdopendir` failure and exhaustive descriptor cleanup checks on each early-return branch remain outstanding.
- **Verification:** source and test additions only. No compiler/test execution, no Android NDK/JNI or Gradle build, no Flutter test/build, no iOS build and no device validation. No mutation API exposed. GitHub Actions remain unused.
- **Next exact task:** add the remaining namespace mutation and cleanup tests, review all error/errno paths, then execute focused and complete native host suites using an approved non-GitHub-Actions environment. M210 remains active.


## 6AD. Entry disappearance and before/after snapshot race tests (2026-12-10)

- Added deterministic injection for a nested directory disappearing after the first snapshot and before `openat`; the test expects fail-closed ENOENT.
- Added directory-to-symlink substitution at the same boundary; the no-follow directory open must reject it.
- Added mutations during the second root directory-stream open to insert and remove entries between the before/after snapshots; both must fail closed with ESTALE.
- Fixed test-fixture cleanup for displaced nested directories and added the missing descriptor-stat callback referenced by the nested `fstat` fault case.
- **Verification:** no C++ compile or test run is claimed. The source archive could not be retrieved through the available web/download path, and no local repository/toolchain is established. No GitHub Actions were used. Android/iOS builds and device tests remain unrun. Installation/mutation remains disabled.
- **Next exact task:** obtain an approved non-Actions C++17 host environment, compile and execute the focused recursive inspector test first, fix all compiler/runtime failures, then execute the complete native host runner. Do not add further mutation capability before these tests run and pass.


## 6AE. fdopendir failure and cleanup regression coverage (2026-12-10)

- Added a deterministic `fdopendir()` failure injection returning `EMFILE` to the recursive inspector host test.
- Asserted the inspector fails closed while preserving the original `EMFILE`, and that both the stream descriptor whose `fdopendir` failed and the root descriptor are closed.
- Strengthened root snapshot race targeting to match both `st_dev` and `st_ino`, avoiding inode-only fixture identification.
- **Verification:** source/test/documentation update only. The focused test and complete native host runner have not been compiled or run. No Android/iOS/Flutter build or device validation is claimed. GitHub Actions remain unused and all restore mutation paths remain disabled.
- **Next exact task:** review remaining early-return cleanup and errno paths, then execute the focused recursive-inspector test and complete native host runner on an approved non-Actions C++17 environment.


## 6AF. fdopendir cleanup-error precedence regression (2026-12-10)

- Extended the fdopendir failure test to inject descriptor-close errors during cleanup.
- Asserted that the original `EMFILE` from `fdopendir()` remains the primary reported error, and that cleanup is attempted for both the failed stream descriptor and root descriptor.
- This is a targeted early-return regression, not exhaustive proof of descriptor cleanup for all branches.
- **Verification:** source/test/docs only; no C++ compilation or test execution. No Android/iOS/Flutter build or device test. GitHub Actions remain unused; receipt mutation/install stays disabled.
- **Next exact task:** finish source audit of remaining cleanup/error paths and then run focused plus complete native host tests in an approved non-Actions C++17 environment.


## 6AG. Entry-budget early-return cleanup precedence test (2026-12-10)

- Added a deterministic case in which the directory snapshot hits the configured entry budget (`E2BIG`) and the subsequent `closedir()` callback also reports EIO.
- Asserted the original `E2BIG` remains the primary error and that the stream-close callback is invoked.
- This covers one additional early-return cleanup branch; it is not exhaustive cleanup proof.
- **Verification:** source/test/docs only. No C++ compile or execution; no Android/iOS/Flutter build or device test. GitHub Actions remain unused and restore mutation remains disabled.
- **Next exact task:** audit remaining cleanup branches, then run focused and full native host tests in an approved non-Actions C++17 environment.


## 6AH. Directory-stream cleanup dispatch assertions (2026-12-10)

- Strengthened the injected `readdir()` EIO test to require exactly one `closedir()` callback invocation.
- Tightened the entry-budget plus close-failure test to require exactly one stream-close attempt while preserving `E2BIG` as the primary error.
- This verifies cleanup dispatch for these two specific branches, not exhaustive resource-leak freedom.
- **Verification:** source/test/docs only; no C++ compile or execution, Android/iOS/Flutter build or device validation. GitHub Actions remain unused and receipt mutation remains disabled.
- **Next exact task:** cover cleanup dispatch for remaining snapshot/stat/open failures and review errno handling, then run focused and full native host tests on an approved non-Actions C++17 host.


## 6AI. Descriptor cleanup assertions for open/stat error branches (2026-12-10)

- Added close-count assertions to injected root-open, nested-open, nested-`fstatat` and nested-descriptor-`fstat` failures.
- Expected owned-descriptor cleanup counts are explicit: 0 after root open failure, 1 after nested open failure, and 2 after either nested stat failure (child plus root).
- **Verification:** source/test/docs only; no C++ compile or execution, Android/iOS/Flutter build or device validation. GitHub Actions remain unused and restore mutation remains disabled.
- **Next exact task:** audit second-snapshot and final-revalidation cleanup branches, then run focused and full native host tests on an approved non-Actions C++17 host.


## 6AJ. Second-snapshot and final-root cleanup regression cases (2026-12-10)

- Added a second-snapshot `fstatat()` failure injection and asserted exactly one directory-stream close and one root-descriptor close.
- Added final root named-entry revalidation failure injection; asserted fail-closed `ESTALE` and exactly one root-descriptor close.
- **Verification:** source/test/docs only. No C++ compile or execution, Android/iOS/Flutter build or device validation. GitHub Actions remain unused and receipt mutation remains disabled.
- **Next exact task:** review all inspector errno/cleanup paths for error-precedence issues, then execute focused and full native host suites in an approved non-Actions C++17 environment.


## 6AK. Snapshot primary-error preservation under cleanup failure (2026-12-10)

- Added combined `readdir()` EIO and `closedir()` EIO injection; asserted the original read error remains primary and the stream close is attempted once.
- Added combined second-snapshot `fstatat()` EIO and `closedir()` EIO injection; asserted the stat error remains primary and stream/root descriptor cleanup is attempted.
- **Verification:** source/test/docs only. No C++ compile or execution, Android/iOS/Flutter build or device validation. GitHub Actions remain unused; restore mutation remains disabled.
- **Next exact task:** finish the inspector source audit, then run focused and full native host tests on an approved non-Actions C++17 host.


## 6AL. Distinct errno proof for primary-error precedence (2026-12-10)

- Made the injected `closedir()` failure errno independently configurable.
- Combined tests now use distinct primary and cleanup errors: `EIO` vs `EBUSY` for `readdir()`, `EIO` vs `ENOSPC` for second-snapshot `fstatat()`, and `E2BIG` vs `EBUSY` for entry-budget cleanup.
- This ensures the assertions prove primary-error precedence rather than merely observing equal errno values.
- **Verification:** source/test/docs only; no C++ compile or execution, Android/iOS/Flutter build or device validation. GitHub Actions remain unused and receipt mutation remains disabled.
- **Next exact task:** finish source audit, then execute focused and full native host tests on an approved non-Actions C++17 host.


## 6AM. Preserve stat errno when descriptor cleanup also fails (2026-12-10)

- Source audit found nested and root preflight stat-failure branches reading `errno` after attempting descriptor cleanup.
- Updated both branches to capture the primary stat error before cleanup; added nested `fstat()` EIO plus descriptor-close EBUSY injection and asserted the primary EIO is retained.
- **Verification:** source/test/docs only; no C++ compile or execution, Android/iOS/Flutter build or device validation. GitHub Actions remain unused and restore mutation remains disabled.
- **Next exact task:** continue reviewing every cleanup path for errno preservation and execute focused/full native host suites on an approved non-Actions C++17 host.


## 6AN. Final revalidation and root-close errno precedence (2026-12-10)

- Corrected root finalization so a recursive inspection failure remains primary if root descriptor cleanup also fails.
- Final root and nested-directory named-entry revalidation now preserve the actual `fstatat()` errno; identity/type mismatches remain `ESTALE`.
- Added tree-read EIO plus root-close EBUSY regression coverage and corrected the final-root stat-failure expectation to EIO.
- **Verification:** source/test/docs only; no C++ compile or execution, Android/iOS/Flutter build or device validation. GitHub Actions remain unused and restore mutation remains disabled.
- **Next exact task:** finish the source audit and run focused/full native host tests on an approved non-Actions C++17 host.


## 6AO. Host execution environment availability check (2026-12-10)

- Reviewed the native host-test runner and current recursive inspector test registration. The runner compiles the filesystem inspector, fault-injection core, receipts transaction, entry-inspection, recursive tree-inspection, and journal-concurrency test binaries, then executes all six binaries.
- Attempted to obtain the exact PR branch in the available local C++17 environment using a shallow Git clone so the focused test and complete runner could be executed without GitHub Actions. The environment could not resolve `github.com` (DNS failure), so no repository checkout was created and no test binary was compiled or run.
- This is an environment/network limitation, not a test pass or a source-code failure. GitHub Actions were not invoked. No Codemagic build was started.
- **Next exact task:** provide an approved non-Actions environment with repository access and a C++17 compiler, then run the focused recursive inspector test and `tools/native_inspector_host_tests/run_host_tests.sh`; capture complete stdout, exit status, compiler version, and commit SHA before marking any test as passed.


## 6AP. Codemagic Build #30 failure review and four source corrections (2026-12-10)

- Reviewed the user-provided Build #30 screenshot and downloaded log. Build ID `6b1ae6d6dbc5e115447847fa`, commit `08afd31`, status failed. The recursive receipt-tree host test aborted because the readdir-failure test expected one directory-close callback but did not inject the close callback into that test's syscall table.
- The same log reports Python tooling: 1,086 tests, 71 failures and 14 errors; Dart formatter changed 27 files; Flutter analyzer reported 1,003 issues, including fatal errors; Flutter unit/widget tests reported 29 failures. These are results for the Build #30 source snapshot only.
- Four source follow-ups were committed on the same M210 branch after that build: inject `InjectDirectoryClose` into the readdir-failure case (`2594bdb`); supply required `onUnlocked` callback in first-launch widget test (`2a65e09`); supply it in widget smoke test (`746579c`); remove the duplicated appended tail from SQLCipher factory source (`b3a61a5`). No project restart or milestone change.
- **Verification:** no follow-up tests or builds have been run on the new head. The Build #30 log is not evidence for or against these later commits. No GitHub Actions used. No Codemagic build started by this work. PR remains open, draft and unmerged; restore installation/rollback/cleanup remain disabled.
- **Next exact task:** run the focused recursive-inspector host test and full native host runner on the current commit using an approved non-Actions environment. Then inspect the current Python failures individually and fix only confirmed source/test mismatches. Do not start another full build until focused native and source-contract checks have been repaired and verified.


## 6AQ. Flutter CI version-pin contract correction (2026-12-11)

- Audited the live M210 branch workflow and its Python source-contract test after repeated reports of formatter/CI failures.
- Confirmed `.flutter-version` pins Flutter 3.38.5, while all three workflow jobs hard-coded `flutter-version: '3.38.5'`; the release-gate test instead required `flutter-version-file: .flutter-version` and incorrectly expected only two jobs to use it.
- Updated all three workflow jobs (format, Android, iOS) to read the single repository pin via `flutter-version-file: .flutter-version`; updated the contract assertion to require exactly three occurrences.
- Commits: workflow `139672544f6405af572567fba8adbb73e5c3de11`; test `1aad9fe5ed92d46c054631c21780e8acd7402433`.
- **Verification boundary:** files re-fetched from GitHub and source text confirmed to contain three version-file pins and a matching count assertion. No Python test was executed; no Flutter SDK, Dart format/analyzer/test, native host test, Android APK or iOS build was run. GitHub Actions remain prohibited by the permanent CI restriction. No Codemagic run has been started or verified for this HEAD.
- **Next exact task:** obtain the Codemagic build result/logs for exact HEAD `1aad9fe5ed92d46c054631c21780e8acd7402433`; run the source/tooling gates before Android packaging, then fix each confirmed failure at its root cause. Do not call this correction a build fix or claim APK success.


## 6AR. Dedicated Android-only Codemagic APK workflow (2026-12-11)

- Added `my-money-manager-android-apk` to `codemagic.yaml` so the requested Android debug APK can be verified independently of the iOS Simulator job.
- The workflow uses the pinned Flutter 3.38.5 environment, validates Android SDK and Java availability, writes Android `local.properties`, then runs the complete existing `scripts/verify_flutter.sh --android` gate before publishing `build/app/outputs/flutter-apk/app-debug.apk`.
- This does not skip Python/native/Dart checks. It isolates the Android build target so an iOS-only failure cannot be mistaken for an Android APK failure.
- Commit: `cba4f58d4b82c42fab8374b2500a4449b20a9c99`.
- **Verification boundary:** Codemagic YAML was re-fetched and the new workflow block inspected. No Codemagic build was started; no shell script, test, Gradle task or APK build was executed. GitHub Actions remain prohibited. Current branch HEAD after this workflow commit: `cba4f58d4b82c42fab8374b2500a4449b20a9c99`.
- **Next exact task:** in Codemagic, select workflow `my-money-manager-android-apk` for branch `m210-native-fault-injection-foundation`; capture the build ID and full logs. Fix each failing gate on the same branch, then rerun this Android-only workflow until the APK artifact is produced and verified. Do not start M211.


## 6AS. User correction: keep Android and iOS verification together (2026-12-11)

- User explicitly requires Android and iOS to be built and verified together on every full build so iOS defects are found and fixed alongside Android, rather than discovered in a later cycle.
- Corrected the previous Android-only workflow decision. Removed the newly-added `my-money-manager-android-apk` workflow from `codemagic.yaml`.
- The canonical full build remains `my-money-manager-cloud-build`, which runs `bash ./scripts/verify_flutter.sh --all` on the same branch/commit and publishes both `app-debug.apk` and `Runner.app` artifacts. Do not use Android-only workflow for future release verification.
- Correction commit: `f0767412f814c9d7ceb39983482042491e7ac37c`.
- **Verification boundary:** Codemagic YAML source re-read; the combined workflow is present and the Android-only block removed. No build or test was run. Both platforms remain unverified until one combined Codemagic build passes all gates and produces both artifacts.


## 6AT. Combined Android+iOS build-path source audit (2026-12-11)

- Re-read the exact live branch HEAD `47759480d31ce0adc1bda35dd2d3f5a6ac38c469`, PR #1 metadata, the Codemagic combined workflow, and `scripts/verify_flutter.sh`.
- Confirmed PR #1 is still Open, Draft and Unmerged. The canonical `my-money-manager-cloud-build` workflow runs `bash ./scripts/verify_flutter.sh --all` and declares both the Android debug APK and iOS Simulator app as artifacts. The temporary Android-only workflow is absent. No GitHub Actions were run.
- Confirmed `--all` executes the Android build and then the iOS Simulator build after the shared Python/native/Dart/Flutter pre-build checks pass. The iOS path requires macOS, Xcode and CocoaPods, and checks the iOS 15.0 Podfile target.
- **New verification risk identified:** the tracked iOS tree contains the custom `ios/Runner/AppDelegate.swift`, `Info.plist`, assets and Podfile, but does not contain `ios/Runner.xcodeproj/project.pbxproj`. The current script therefore generates the missing Xcode project during the hosted build using `flutter create --platforms=ios`, preserving the Podfile and then aligning the generated deployment target. This source-level fallback has not been executed on the current HEAD. The build must verify that scaffold generation retains the existing custom AppDelegate implementation and produces a valid Simulator app; do not infer success from the presence of the script.
- **Version/documentation discrepancy:** Codemagic pins Xcode 26.6, while a comment in the iOS scaffold path refers to Xcode 27.2. This is a stale comment, not evidence of a build failure. It should be aligned with the tested/pinned Xcode version when the build path is next edited.
- **Verification boundary:** no tests, C++ compilation, Dart checks, Gradle/JUnit, Xcode build, Codemagic run or artifacts were executed/produced in this audit. The current source tree and PR metadata were read from GitHub only.
- **Next exact task:** execute the single canonical Codemagic `my-money-manager-cloud-build` for this exact branch/HEAD when the user can provide the Codemagic run/log access. Inspect scaffold generation first, then all shared checks, Android tests/APK, iOS build/Runner.app. Fix confirmed failures on the same M210 branch. Do not run Android-only or GitHub Actions; do not start M211.


## 6AU. Native host-suite diagnostic aggregation (2026-12-11)

- Source audit confirmed the native host runner used fail-fast shell execution. A failure in an early C++ compile/test could prevent later independent native binaries from running, hiding additional failures in the same verification attempt.
- Updated `tools/native_inspector_host_tests/run_host_tests.sh` to compile and run each of the six native host suites independently, continue after individual compile/runtime failures, clean all temporary binaries on exit, and return nonzero after reporting all outcomes if any suite failed.
- Added deterministic regression harness `tools/ci_tests/test_native_host_runner_aggregates_failures.sh`. It injects one compile failure and one runtime failure and asserts all six compile attempts, five eligible test executions, both failure reports and a nonzero overall exit.
- Integrated the regression harness into `scripts/verify_flutter.sh` pre-build checks and shell syntax validation. Recorded BUG-036 in the permanent bug register.
- **Commits:** `60d9c89b789d70289201460073ed14adb6b88fce`, `01c4edf3a9abc46d19dfd38ef2552ffe2cd97666`, `c53a8b7926109548ff6b782beb076c560332ed57`, bug register `67b2e12342eaeead18f2abd5ecb3b29bc9c8aae2`.
- **Verification boundary:** changes are source committed only. The deterministic regression, C++ compilation and native suite execution have not been run. No Flutter, Android or iOS build is claimed. GitHub Actions remain unused; combined Android+iOS Codemagic remains required.
- **Next exact task:** run the deterministic regression harness and full native runner on an approved non-Actions environment. Then continue M210 P0/P1 app workflow verification and execute the single combined Android+iOS build on the exact resulting HEAD.


## 6AV. P0 onboarding/profile lifecycle source audit: security navigation correction (2026-12-11)

- Re-read the current first-run gate, first-launch password setup, existing-install app lock, app session manager, profile list/create/switch flow, router and related widget tests from the active M210 branch.
- Confirmed the intended high-level sequence in source: fresh install selects Welcome/password setup; successful credential creation unlocks the app session and routes to Profiles; first profile creation provisions its encrypted database and routes to offline registry-recovery setup; completing or explicitly skipping that registry-only recovery step routes to Dashboard. Existing installs retain the app lock and successful app unlock routes to Profiles for explicit encrypted database reopen.
- Found a concrete navigation defect in three Profiles screen shortcuts: Master Password & Unlock, Offline Recovery Key and Profile Key Migration used Navigator named-route navigation even though the application is configured with MaterialApp.router and those paths are registered with GoRouter. Replaced them with the registered GoRouter `context.push` paths.
- Fix commit: `526640ca6f9568a2b9bb3ccc186e21e612828df6`; defect recorded as BUG-037 in the permanent bug register.
- **Verification boundary:** this was a GitHub source audit and source correction only. Existing first-launch widget tests were inspected but not executed. No profile lifecycle widget/integration test, Dart analyzer, Flutter test, Android build, iOS build or physical-device test was run. Do not mark onboarding/profile P0 issues closed based on this source review.
- **Next exact task:** add/execute focused navigation coverage for the three security shortcuts and continue P0 lifecycle audit across profile creation failure/retry, profile switching, app relaunch, wrong-password rejection and profile data isolation. Then run the shared native/Python/Dart gates and the single combined Android+iOS Codemagic build on the exact resulting M210 HEAD. Keep PR #1 open, draft and unmerged.


## 6AW. P0 profile provisioning rollback handle-ownership audit (2026-12-11)

- Audited `MasterPasswordProfileDatabaseProvisioner.create()` and its failure compensation path.
- Found that if the database factory returned an opened handle tagged to a different profile, the ownership assertion threw but rollback attempted to delete the database before closing that already-open handle.
- Corrected the sequence: keep the returned handle pending until ownership validation succeeds; on validation failure close it before deleting database material. If close fails, abort destructive compensation and preserve the database plus wrapped key for recovery. The transient database-key buffer is still cleared by the outer finally block.
- Added two deterministic regression cases: (1) wrong-owner handle closes before database/envelope cleanup; (2) injected handle-close failure preserves database and wrapped key while clearing the transient key buffer.
- Commits: production fix `5c5619eeca42c4046d67027ef2ec381784ec6083`; tests `9d88d4b18b3ae29b7713e6dcc60ec281ec4e56c9` and `40f7dabc3f4dbb8f62e5b18a2130d40fac7d0370`; BUG-038 `f7cd08de4026c1a2d311bc7b55c7f81f9ea0e724`.
- **Verification boundary:** GitHub source re-read only. The two new tests and existing provisioner test file have not been executed. No Dart analyzer, Android build, iOS build or device test is claimed.
- **Next exact task:** run the provisioner and profile session tests in a real Flutter environment, then continue auditing first-profile creation/retry and cross-profile isolation. Run Android and iOS together in the canonical Codemagic full build. Keep PR #1 open, draft and unmerged; do not start M211.


## 6AX. P0 profile provisioning rollback pre-creation deletion guard (2026-12-11)

- Extended the provisioning rollback audit after identifying that the catch block could call `databaseFactory.delete(profileId)` even when key-envelope creation failed before this attempt had called `createEmpty()`. A stale/orphaned database at that ID could be deleted by a provisioning attempt that had not created it.
- Added `databaseCreationStarted`, set immediately before `createEmpty()`. This still compensates for partial database creation if `createEmpty()` throws, but it prevents database deletion for failures during credential verification, key derivation, encryption or envelope persistence.
- Added regression coverage using a pre-existing database sentinel and injected envelope-store write failure. The test asserts that no database deletion is attempted and the sentinel remains unchanged. This complements BUG-038's wrong-owner-handle close-order and close-failure preservation tests.
- Commits: production guard `4e6a83ee4e33eced1209274907e0b01bc7517b9f`; regression `214e9f10acf1ed2fcc5a55426171d20354addb7c`; assertion-scope correction `945e45fd6c62685d18c96ec60affa1c869c5763e`; bug-register update `6689f694098861cd6ab9c5ffe2a8b933a92adbea`.
- **Verification boundary:** source committed and re-read. The provisioner test file, including all new rollback cases, has not been executed. No Dart/Flutter, Android or iOS result is claimed.
- **Next exact task:** execute all provisioner/session lifecycle tests in a real Flutter environment, then perform the single combined Android+iOS Codemagic verification on the exact resulting M210 HEAD. Keep PR #1 open, draft and unmerged.


## 6AY. P0 newly provisioned profile handle ownership during replacement (2026-12-11)

- Continued the profile lifecycle audit across the create path after provisioner success. Found that ProfilesScreen opened a new profile database handle, then closed the previous profile before registering the new handle with ProfileDatabaseSessionController. If closing the previous handle failed, the new live native handle was not owned by the session controller, leaving retry/lock cleanup unable to reliably manage it.
- Added replaceActiveWithCreatedHandle(): register the newly provisioned handle first, then close the previous profile. If close fails, both handles remain in the controller's ownership map so closeAll()/switch retry can drain them safely. Updated ProfilesScreen to use this replacement operation.
- Added a deterministic controller regression test: inject one failure closing the previous profile, assert both handles remain registered and the old profile remains active, then call closeAll() and assert both handles close and session state clears.
- Commits: controller `668414632a7748ce0e1dd1d984d25094f3d9f189`; Profiles screen `ea0636bdd5c735cb6ad83ccd6dbe49669bf0b697`; test `52f58521a71a5df42c9ac5f00bf7622737a9c01a`; BUG-039 register `2e0b2a31db98bbe7f65d37556165bcb33630fd26`.
- **Verification boundary:** source changes and regression test are committed but not executed. No Dart format/analyzer, Flutter test, Android build, iOS build or device test is claimed. GitHub Actions remain prohibited. Use only the combined Android+iOS Codemagic gate when hosted verification is run.
- **Next exact task:** re-read the four changed files and latest PR head; inspect the new test for formatting/type issues; run the focused and complete profile-session tests in a real Flutter environment. Then continue P0 create/retry/reopen audit and complete combined Android+iOS verification before M210 closure. Keep PR #1 open, draft and unmerged; do not start M211.


## 6AZ. Profile replacement success-path regression coverage (2026-12-11)

- Extended the BUG-039 controller regression coverage to include the normal successful replacement path, not only the injected close-failure path.
- The success test opens an existing profile, replaces it with a newly provisioned handle, and asserts that the previous handle is closed, the new handle is active and remains open, only the new profile is registered as open, and a subsequent closeAll() completes.
- Test commit: `4982383b18dd7e096ef67ad3bbd458e7a596ea7c`; BUG-039 register update: `920456bbe99fd92acac25173907d9fa26bb23d54`.
- Follow-up source formatting adjustment to keep the multi-profile ID expectation readable: `f8729657f714c7ff7ab953c9444259495955569f`. Flutter formatter is still not available in this environment, so this is a manual layout adjustment, not formatter verification.
- **Verification boundary:** test source only; it has not been executed. No Dart formatting/analyzer, Flutter test, Android build, iOS build or device verification is claimed.
- **Next exact task:** run the complete `profile_database_session_controller_test.dart` and provisioner test suite in the pinned Flutter 3.38.5 environment; then continue the full P0 lifecycle matrix and combined Android+iOS build gate. Keep PR #1 open, draft and unmerged. Do not start M211.


## 6BA. P0 profile replacement versus concurrent session lock (2026-12-11)

- Continued the P0 profile lifecycle audit after BUG-039. Found a race in which `replaceActiveWithCreatedHandle()` could be suspended while closing the previous profile; a concurrent `closeAll()` could then close both registered handles, after which the stale replacement continuation could set the closed new handle as active.
- Added a lifecycle-generation guard to reject the replacement after any lock/close transition that occurs during the await. The guard runs after the previous-handle close and before changing the active profile ID.
- Added a deterministic blocking-close regression: pause the previous handle's close, begin `closeAll()`, release the close, and assert the replacement rejects and both handles are closed with no active/open profile remaining.
- Commits: controller fix `2223f6c124af11ee36dcf56a9ead33586e8c8ef4`; regression test `bea676a99c2ecbda9d3686e9c61648d62d68e23a`.
- **Verification boundary:** source committed only. The new test and full controller test file remain unexecuted. No Dart format/analyzer, Flutter test, Android build or iOS build is claimed. GitHub Actions remain prohibited; only the combined Android+iOS Codemagic workflow is permitted for hosted full verification.
- **Next exact task:** run the focused race regression and complete profile session-controller tests on pinned Flutter 3.38.5, then continue first-profile create/retry/reopen and profile data-isolation audit. Keep PR #1 open, draft and unmerged; do not start M211.


## 6BB. P0 profile registry concurrent mutation integrity (2026-12-11)

- Audited first-profile creation and registry mutation paths. Found a stale-snapshot race: concurrent create operations could both read the same registry list and write independent snapshots, with the last write silently dropping the other profile. Rename, archive and provisioning compensation shared the same read-modify-write exposure. The encrypted file store's write queue alone did not protect the earlier reads.
- Added a registry-level serialized mutation queue covering create, select, rename, archive and failed-provisioning compensation. `listProfiles()` waits for pending mutations before reading.
- Added a deterministic concurrency regression with a store that blocks the first read while a second create is requested, then verifies both profile records survive.
- Commits: registry fix `6676799debcca34cc8d02bfc5c2e0d23d92506d8`; regression `c6c45036a2fd7b76e3cfd3410ec29090bf79965e`; formatting follow-up `7fb2306c7215f86d4f339f7c9b1a000498ac8464`.
- **Verification boundary:** source only. The new regression and complete registry/encrypted-store tests remain unexecuted. No Dart formatter/analyzer, Flutter test or Android/iOS build is claimed. GitHub Actions remain prohibited; hosted full verification must use the combined Android+iOS Codemagic workflow.
- **Next exact task:** execute concurrent registry test plus full profile registry and encrypted registry-store suites on Flutter 3.38.5; then continue P0 first-profile retry/reopen and M210 restore durability gates. Keep PR #1 open, draft and unmerged; do not start M211.


## 6BC. P0 new-device restore partial-commit audit finding (2026-12-11)

- Audited the cross-device profile registry installation sequence after the concurrent-registry mutation review.
- Confirmed that `installOnNewDevice()` persists the recovery envelope and recovered registry key before importing the encrypted profile snapshot. If snapshot import fails after key persistence, the key/envelope remain, while the normal retry preflight rejects the now-nonempty target. The current sequence has no demonstrated rollback or resumable recovery path for this partial commit.
- Recorded as BUG-042, P0. No speculative cleanup was added: a safe correction must distinguish newly installed key/envelope material from pre-existing or concurrently created user data.
- Required next implementation: an ownership-aware crash-safe transaction or resumable state machine spanning secure key storage, recovery envelope and encrypted registry snapshot. Inject failures after each persistence boundary and prove retry behavior without overwriting existing data.
- **Verification boundary:** audit and documentation only. No BUG-042 fix or test is committed. No Dart format/analyzer, Flutter test, Android build, iOS build or device verification is claimed. GitHub Actions remain prohibited; hosted full verification must use the combined Android+iOS Codemagic workflow.
- Keep PR #1 open, draft and unmerged. Do not start M211.


## 6BD. BUG-042 resumable new-device registry restore implementation (2026-12-11)

- Implemented an idempotent recovery-resume protocol across `RegistryRecoveryManager` and `ProfileRegistrySnapshotInstallationService`.
- Incoming recovery envelopes are authenticated before persistence. Existing secure registry key material is accepted only if it matches the recovered key; an existing recovery envelope is accepted only if its bytes exactly match the incoming envelope. Mismatched pre-existing material is rejected and never overwritten or deleted.
- Recovery installation now resumes missing steps: envelope present/key absent; key present/envelope present; and clean target. The installer authenticates the profile-scoped encrypted snapshot using the recovered key before installation.
- Added exact encrypted-snapshot identity detection. If the registry snapshot already exists, retry succeeds only when it is byte-for-byte the requested snapshot and decrypts to exactly the expected profile. Unrelated or different registry state remains protected. Repeated installation of the exact completed snapshot is idempotent.
- Existing-snapshot verification uses the non-key-creating verification method, avoiding accidental creation of a new random registry key while inspecting existing restore state.
- Added deterministic regressions for interruption after envelope persistence, interruption after secure-key persistence, snapshot promotion failure after key installation, and repeated exact-snapshot installation. Existing wrong-recovery-key, pre-existing-registry and profile-ID mismatch coverage remains.
- Commits: recovery resume `f026a107d49d76c63b4ba0020ffe693c9b915800`; exact snapshot identity `4c41f5947facc42b177a93c855987da7f5c0f3a5`; installer `830c78c26d723e5e8b27769a035a657764ebb001`; mutable key cleanup `948e505e061c870749add320df00057138fdb36d`; regression tests `138214e3b9fda14873427c76a029a2cb218f4d49`; process-restart retry tests `06df8026692620a8c11a678f18cb38135bacb8bc` and `889703d50dfdab25bace4d0b8b8798a13f723b11`; existing-snapshot verification correction `91e49816dcbe856fd3b7ba47444c9a7dbedcb42c`.
- **Verification boundary:** source re-read only. No Flutter test, Dart format/analyzer, Android build, iOS build or device verification is claimed. Cross-process concurrent installation and actual power-loss durability remain open verification requirements.
- Next: run the focused profile registry snapshot installation and registry recovery manager suites on pinned Flutter 3.38.5; then add and execute concurrent-installer/process-restart fault injection. Keep PR #1 open, draft and unmerged. Do not start M211.

## 6BE. BUG-042 restore installer serialization follow-up (2026-12-11)

- Added a retained sidecar lock file and exclusive OS advisory file lock around the complete new-device verify/resume/install operation. The lock is acquired before inspecting partial key/envelope/snapshot state and released after final registry verification; process exit releases the OS lock.
- Added a concurrent two-installer regression using separate installer, recovery-manager and registry-store instances targeting one destination directory.
- Source commits: bc03c8431bbcf19aef3fe301aab121409c958789, 580eb7a18ed7ee9574a3953310cddf772c3f8675, f2e6bbd6f5f269d13b3cc588e82b47961d75d8e4.
- Verification boundary: not executed. Same-process test coverage is not proof of cross-process OS locking, Android/iOS plugin/filesystem behavior, or power-loss durability. Other registry writers are not yet coordinated through this restore lock.
- Next: execute the focused restore suite and recovery-manager suite on pinned Flutter 3.38.5; add subprocess contention and termination coverage where supported; run the single combined Android+iOS Codemagic workflow. Keep PR #1 open, draft and unmerged. Do not start M211.
- Added a lock-release regression: an injected exception inside the guarded operation must still release the OS lock so a second store instance can acquire it. Commit: 2553b1d14c6310ceee611a3ca86e6b40ef2d9b3e. Not executed.

## 6BF. BUG-043 cross-device preflight-to-commit serialization audit (2026-12-11)

- Audited the cross-device preflight service and restore commit boundaries. `CrossDeviceProfileRestorePreflightService.verify()` is explicitly read-only and its documentation requires callers to serialize preflight with later installation. The registry snapshot sidecar lock added for BUG-042 is scoped only to `ProfileRegistrySnapshotInstallationService.installOnNewDevice()` and is not held across database/receipt key persistence and the subsequent backup restore commit.
- Recorded BUG-043 as P0. Do not claim end-to-end cross-device restore serialization based on the registry-only lock.
- Required next work: trace production callers and all mutation owners; define one transaction coordinator and shared lock spanning preflight through commit/rollback; ensure all competing writers cooperate; add deterministic race/failure tests.
- Verification boundary: audit/documentation only. No source fix or runtime test is claimed. Keep PR #1 open, draft and unmerged. Do not start M211.

- Follow-up production-wiring trace: `ProfileBackupRestoreScreen` currently wires only the already-installed local-profile restore path through readiness/execution coordinators. It does not invoke cross-device preflight, registry snapshot installation, or portable database/receipt key installation. The portable key installation services require an existing local registry (and receipt-key installation additionally requires the database key). This means the current UI path is not a complete new-device restore flow. Identify the intended new-device entry point and integrate the whole operation before choosing the transaction-lock owner; do not retrofit a lock into the unrelated local restore path.


## 6BG. Codemagic Build #31 failure analysis and targeted corrections (2026-12-11)

- Inspected the downloaded Codemagic Build #31 log for commit 3c192d2. The combined workflow reached the full verification script using Flutter 3.38.5, Dart 3.10.4 and Xcode 26.6.
- Native receipt-tree test failure was an incorrect test expectation: the second-snapshot stat failure closes both the initial and second snapshot streams. Updated both corresponding expected close counts from one to two; root descriptor close remains exactly one.
- BUG-042 concurrent installer test failed because POSIX advisory record locks may be process-associated. Added a static per-absolute-lock-path Future queue to serialize same-process store instances before acquiring the OS-level lock. The OS lock remains necessary for independent processes. Recovery-envelope import now uses a unique random staging filename to avoid shared temporary-file collisions.
- Corrected a Flutter test compile error by passing a Directory to inspectSqlCipherRestoreLayoutInDirectory while creating a regular file at that directory path for the negative test.
- Commits: 94859e889f6b9313a36d040ce84151934985d10e; 3058117f927f612480f3d5d9a33168cdb92a5529; 3fac3e529e1748a54af1503f3eb134209b03837f; 34ed3c789b95b1b7b73a58a87dcb329361a84717; 9f776c75e5a561fdcd44d766c7a1d4dbe18888d2.
- Build #31 remaining evidence: Python tooling suite 1,086 tests with 68 failures and 16 errors; Dart formatter changed 34 of 350 files; analyzer reported 572 issues; Flutter suite ended with 9 failures. The verification script stopped before platform builds, so this run produced no validated Android APK or iOS Simulator app.
- Verification boundary: all five corrections are source-only commits and have not been executed. No test, analyzer, formatter, native compile, Android build or iOS build pass is claimed.
- Next: run focused BUG-042 restore/recovery tests, receipt-tree native test and restore-layout Flutter test; classify and fix the full Python and analyzer output; then rerun the full combined Android+iOS Codemagic workflow on the exact resulting HEAD. Keep PR #1 open, draft and unmerged. Do not start M211.


## 6BH. Build #31 Python source-contract alignment (2026-12-11)

- Corrected three stale source-contract tests based on direct comparison with current branch source: normalize Dart whitespace in account currency display assertions; align cross-device preflight order assertions with the resumable installOrResumeOnNewDevice API; and locate a multiline restore failure test declaration using a regular expression.
- Commits: `8816656c57dbb5b30c47c3b4b26b91952dc579b7`, `57c26726ea3b065c096bc98ddf922266a4f1b9fe`, `c8d29483e880897b481bf09f0b79bf77de615f8d`.
- Verification boundary: source changes only. Python tooling tests have not been rerun; Build #31's 68 failures and 16 errors remain the last measured results until a new combined build provides fresh evidence.


## 6BI. Native journal source-contract alignment (2026-12-11)

- Build #31 reported four Python errors in `test_restore_compensation_native_durable_journal.py` because assertions still searched for inline `writeAll` and direct write/fsync calls that had been extracted into dedicated production coordinators.
- Audited the current Android and iOS implementations. Android delegates partial writes, file fsync and parent-directory fsync to `DurableJournalWriteCoordinator` through `AndroidJournalWriteOperations`. iOS delegates the equivalent sequence to `RestoreDurableJournalWriteCoordinator` through the Darwin write/fsync adapter.
- Updated four contract tests to check the real coordinator-to-adapter wiring and write/sync ordering.
- Commit: `ce6efe29ea12d8e0b94603523816135f7ce11bd8`.
- Verification boundary: source inspection and test-file update only. No tests or platform builds were executed. The correction must be confirmed by the next Codemagic combined Android+iOS run.


## 6BJ. Build #31 Python source-contract follow-up (2026-12-11)

- Re-read the actual 2.1 MB Codemagic Build #31 log and traced all 16 Python `ERROR` entries to their corresponding current test and production source.
- Confirmed the cross-device preflight error was already corrected to the current resumable `installOrResumeOnNewDevice` path in commit `57c26726ea3b065c096bc98ddf922266a4f1b9fe`.
- Confirmed four native durable-journal errors were updated for the Android `DurableJournalWriteCoordinator` and iOS `RestoreDurableJournalWriteCoordinator` adapters in commit `ce6efe29ea12d8e0b94603523816135f7ce11bd8`.
- Updated eleven further Python source-contract errors in commit `71d10ef154bd9f0fe047669bf01f608c44cf5866`, across backup restore failure matching, ledger settlement ordering, profile database lifecycle, restore finalization, fresh journal authorization, preservation UI wiring and selected-generation evidence field-count matching.
- Source inspection confirms the ledger edit guards remain before the linked finance transaction update inside a database transaction. Profile creation verifies the master password before registry mutation, provisions the new database, and switches through `replaceActiveWithCreatedHandle`; the database factory retains a handle until native close succeeds.
- These are test-contract corrections, not production runtime changes. No Python tests have been rerun, so the Build #31 count of 16 errors is still the last measured result and no reduction is claimed.
- Next verification: rerun the complete Python tooling suite on this exact HEAD. Then classify every remaining assertion failure against current source, fix formatter/analyzer and Flutter test issues, and only after all pre-build gates pass run the combined Android + iOS Codemagic build. Do not start M211. Keep PR #1 open, draft and unmerged.


## 6BK. Codemagic pre-build diagnostic workflow (2026-12-11)

- Added `my-money-manager-prebuild-gates` to `codemagic.yaml`. It runs the complete `scripts/verify_flutter.sh --checks` gate on the pinned Flutter 3.38.5 / Xcode 26.6 macOS runner without starting Android APK or iOS Simulator builds.
- The workflow retains the complete console output and exit code as downloadable artifacts, including the independent C++ host, Python tooling, Swift host, Dart formatter, Flutter analyzer and Flutter test results.
- Purpose: diagnose and fix every pre-build blocker without repeatedly spending time on platform builds that the fail-closed script would stop before reaching.
- This workflow is a diagnostic gate, not a successful application build. It does not produce an APK or iOS app. Once it passes, run `my-money-manager-cloud-build`, which repeats all pre-build checks, runs the Android Gradle unit tests, builds the Android debug APK, and builds the iOS Simulator app.
- Verification boundary: workflow definition committed only. Codemagic has not run this workflow. No test or build pass is claimed. Do not use GitHub Actions. Keep PR #1 draft and unmerged; do not start M211.


## 6T. Build #31 exact-HEAD pre-build failure triage (2026-12-12)

- Codemagic Build #31 was run against commit `a4f53287b3d45be97742e31ca4c3803b1012a127` on `m210-native-fault-injection-foundation`. The pre-build workflow failed before Android/iOS platform builds; no release artifacts were produced by that run.
- The attached log reports: native receipt-tree host test aborted at the second-snapshot stat-failure cleanup assertion; Python tooling suite ran 1,086 tests with 68 failures and 16 errors; Flutter analyzer reported 572 info diagnostics; Flutter unit/widget suite ended with 9 failures. Native host runner had one receipt-tree inspection failure. Platform build gates did not execute after the pre-build failure. Treat these as the measured baseline for that exact commit only.
- Re-traced the native receipt-tree failure. The injected receipt stat failure was configured for call 2, but call 2 is the opened-file identity revalidation. The intended second directory snapshot is call 3. Updated the test fault trigger to call 3 so the test reaches the second-snapshot cleanup path.
- Test-only correction commit: `bce4d8d07055c6ff82f511e8596973722256664b`. Follow-up documentation commit: `f15416d04a86946c88c9c97ecb1a8d2a94610bff`. The branch head must be re-read after this documentation commit; do not assume either source/test commit has passed.
- Verification status: NOT TESTED after correction. No native host rerun, Python rerun, analyzer rerun, Flutter test rerun, Android build or iOS build is claimed.
- Next execution order: (1) run focused receipt-tree host test; (2) run complete native host runner; (3) classify and fix all 69 Python failures plus the error against current source, preserving production behaviour; (4) resolve analyzer diagnostics by severity and correctness, not by blanket suppression; (5) isolate and fix the 9 Flutter widget/unit failures, especially the existing-install password unlock test and text-input lifecycle exceptions; (6) rerun all pre-build gates on one exact commit; (7) only then run combined Android and iOS builds and device checks.
- Permanent constraints: GitHub Actions remains disabled. Use Codemagic only when the pre-build gate is ready. Keep PR #1 open, draft and unmerged. Do not start M211. Destructive restore, rollback and recovery-artifact deletion remain disabled until the platform-specific durability gates pass.


### 6U. Existing-install unlock IME disposal correction (2026-12-12)

- The Build #31 Flutter failure trace for the existing-install unlock navigation test showed `EditableTextState.dispose` failing with `unfinished batch edits: 1` as the password TextField was removed during successful navigation.
- Source comparison found FirstLaunchSetupScreen explicitly unfocuses before navigation, while AppLockScreen did not. Added `FocusScope.of(context).unfocus()` after successful credential verification and before `onUnlocked()` navigation.
- Commit: `1ae51fff2b4033110f3dac0a0d5b52bdb86b9b33`. Bug register updated with the source trace and verification boundary.
- Status: FIX IMPLEMENTED, NOT TESTED. Rerun the targeted existing-install unlock widget test, full Flutter test suite, and physical Android password/IME sequence. Do not claim the original erase/retype defect is closed based on this correction.


### 6V. Build #31 seven Flutter test failures classified (2026-12-12)

- Re-read the exact seven Flutter [E] entries from the Build #31 log. Two profile-session tests had invalid asynchronous failure observation / injected the close error into the wrong handle. The native journal test expected a literal backslash-n rather than a newline. The category test accidentally seeded a same-kind duplicate. Two schema source tests asserted version 18 despite the current v19 schema. The existing-install unlock navigation test exposed an IME/TextField disposal lifecycle issue; AppLockScreen now unfocuses before navigation.
- Corrections were committed on the active branch: `d2976db`, `70e38e2`, `f8ec4bc`, `f4c6fb5`, `42217ca`, `90dbba5`, plus the production unlock focus correction `1ae51ff`.
- Native receipt-tree fault-injection targeting was corrected separately in `bce4d8d`.
- These are source/test corrections only. The seven-test Flutter suite has not been rerun; do not claim the failures are resolved yet.
- Analyzer result was 571 diagnostics, all reported at info severity in the captured log; there were no analyzer warning/error severity entries in that log. The gate still exited nonzero, so classify the lint policy and resolve the infos without blanket suppression.
- The Python tooling suite's measured Build #31 baseline is 68 failures and 16 errors. The list spans restore/security contracts, finance/ledger contracts, notifications, TrackWallet import/PDF and project-plan guards. Every failure must be checked against current production behavior before deciding whether the source or test is stale.


### 6W. Python Build #31 error and obvious stale contracts corrected (2026-12-12)

- Fixed the one Python ERROR by changing the restore-finalization source contract to anchor to the current compensation boundary after the authenticated-generation rethrow guard. Commit `d69a163`.
- Corrected the schema-alignment contract to assert the actual v19 marker, and corrected the account-currency source contract for a line break after `_money(`. Commits `9d4b08f` and `d8f22de`.
- These changes address test expectations only. No Python test was rerun, so the recorded 69-failure/1-error result remains the only measured result for Build #31. The new test status is unverified.


### 6X. Build #31 baseline reconciled against original Codemagic log (2026-12-12)

- Directly re-read the original Library log `run_flutter_checks_and_build_android_plus_ios_simulator.log (23).txt`. This supersedes any earlier summary with different counts.
- Exact baseline on the logged Build #31 commit: 1,086 Python tests: 68 failures and 16 errors; native host runner: one receipt-tree inspection runtime failure; Dart format: 34 files changed; analyzer: 572 info diagnostics, gate exit 1; Flutter unit/widget suite: 9 failures, progress ended at +889 -9. No Android APK or iOS Simulator artifact was produced because pre-build gates failed.
- The nine Flutter [E] test entries are: simultaneous snapshot installers; SQLCipher restore artifact layout; two profile-session replacement tests; native journal newline assertion; existing-install unlock navigation; category duplicate fixture; notification schema v18 test; budget currency schema v15 test. Corrections for these have been committed or are recorded in the active branch, but none is yet verified by a post-fix run.
- Previous notes that stated 69 Python failures/1 error, 571 analyzer issues, or seven Flutter failures were inaccurate. Use the above measured counts until a fresh run produces new results.
- Next: rerun the focused receipt-tree native test and complete native host runner, then rerun Python and Flutter checks on one exact HEAD. Do not start platform builds until every pre-build gate passes.


### 6Y. Concurrent installation and lock-screen Overlay corrections (2026-12-12)

- Re-read the original Build #31 error details. The simultaneous registry installer test failed because the import temporary file had a shared fixed name. Current source uses a cryptographically random per-import temporary filename, and the snapshot installer lock serializes same-process callers before acquiring the OS lock. These changes are present in the active branch but remain unverified.
- The SQLCipher artifact-layout compile error was a test fixture type mismatch (File passed where Directory is required). Current test passes a Directory and creates a File at the same path to preserve the invalid-root scenario. Not rerun.
- The existing-install unlock test exposed both a missing Overlay ancestor and unfinished IME batch edits. `AppSessionGate` is mounted above the GoRouter Navigator by `MaterialApp.router.builder`; its lock screen therefore lacked the Navigator Overlay. Added a stable OverlayEntry host around the gate, with entry invalidation on child updates. This is a production composition correction, not a test-only overlay mock. Existing AppLockScreen unfocus-before-navigation remains in place.
- Commits: `b7477d1` and formatting follow-up `4464af5`; the earlier IME unfocus correction is `1ae51ff`.
- Status: SOURCE/TEST FIXES COMMITTED, NOT TESTED. Rerun the concurrent installer test, SQLCipher artifact layout test, existing-install unlock/navigation test and password erase/retype widget test before any closure claim.


## 6Z. BUG-043 final promoted receipt-tree safety gate (2026-12-12)

- During source review of the production-shared C++ C/O/S transaction coordinator, found that `ValidAfterPromote()` did not require the final recursive `all_tree_entries_safe` evidence, although preflight and post-preserve validation required it and the state-machine design requires a final tree reinspection.
- Fixed the final predicate to require `all_tree_entries_safe` alongside root/parent identity, same-filesystem, descriptor-relative no-follow and descriptor-revalidation evidence. Commit: `1315828bcbcd16b2b936295d10e000626b3a9fd0`.
- Added a host fault-injection test that makes the third inspection (post-promotion) report an unsafe tree and requires a manual-review result rather than install success, preserving both generations and the journal evidence. Commit: `131060bf498296f625df37247e65773e8ff4cbc3`.
- Verification: source and test committed; NOT EXECUTED. Do not mark complete until the registered native host suite passes on this exact HEAD. Android JNI/Kotlin adapter and iOS implementation remain unimplemented; receipt installation and rollback remain fail-closed.


## 6AA. BUG-044 nested receipt-tree snapshot cleanup accounting (2026-12-12)

- Re-read the attached `run_all_independent_pre_build_checks_and_retain_full_log.log.txt`. The native host suite passed the filesystem inspector, journal fault-injection, receipt-directory transaction and receipt-entry tests, then aborted in receipt-tree inspection because it expected two directory-stream closes.
- The receipt-tree inspector recursively takes before/after snapshots for both the root and its nested directory. The second root snapshot is the injected failure, so four stream-close attempts are expected, not two.
- Updated both relevant assertions to expect four closes and changed the double-failure fixture to fail only the fourth close. This ensures the second-root-snapshot stat failure is reached and remains the primary error while its own stream-close failure is injected.
- Commit: `1eac8ec62c0db2af6e2aa42e704447146ea65254`.
- Verification: source/test update only, NOT EXECUTED. Current environment has no repository checkout/native compiler toolchain and cannot resolve GitHub hosts. Codemagic pre-build native host runner must confirm it on exact HEAD. Do not start Android/iOS platform builds until all pre-build checks pass.


## 6AB. BUG-045 native journal channel mock assertion boundary (2026-12-12)

- The attached Flutter log showed `native journal creation persists exact initial prepared snapshot` failing as a `PlatformException`. Inspection of the current test found a Flutter matcher assertion running inside the asynchronous MethodChannel mock handler. A matcher failure is translated by the platform test messenger into a platform exception, hiding the original assertion.
- Changed the test to capture the callback's journal contents, validate the decoded initial prepared snapshot, then assert the trailing newline after the native-store call completes. No production journal code changed.
- Commit: `c6d4499f04cd8d95667626dacb7f77405b319006`.
- Verification: committed, NOT EXECUTED. The focused test and full Flutter suite must pass on Codemagic before closure.


## 6AC. BUG-046 reconciler source-contract test alignment (2026-12-12)

- Three Python source-contract failures expected monotonic history and in-flight completion phrases to be implemented directly in the crash reconciler. Current production architecture delegates each adjacent transition to `CompensationTransactionJournal.isValidSuccessor()`, which enforces identity binding, exact completed-operation prefix, next-operation intent, matching completion, and exact manual-review preservation. Flutter runtime tests cover skipped transitions and in-flight interruption.
- Updated the Python tests to assert this delegation and inspect the protocol implementation and corresponding runtime tests. Production code was not changed.
- Commit: `3b11ad09aa3adedb753a81f5d321d43f3cb49d66`.
- Verification: committed, NOT EXECUTED. Full Python suite remains pending.


## 6BL. Held profile-lock descriptor path-replacement regression (2026-12-14)

- Extended the held-lock identity host test with a real temporary file and duplicated descriptor. It verifies the original and duplicate identify the same regular file, then unlinks/recreates the pathname and requires the original descriptor identity not to match the replacement file.
- Test commit: `f832d8c87073ae9a139f20799bc98942ee3e315c`.
- Focused verification: compiled and executed the reviewed header/test in a temporary mirrored source tree with `g++ -std=c++17 -Wall -Wextra -Werror -O2`; result: `PASS: lock descriptor identity rejects path replacement`.
- Verification boundary: the complete repository native host runner, Android JNI/NDK compile and Android device test remain unexecuted. A local `git clone` attempt could not resolve `github.com`, so no full checkout was available in this environment. No full-suite PASS is claimed.
- M210 remains active; do not start M211 or enable restore/rollback mutation paths. Keep PR #1 open, draft and unmerged; GitHub Actions remain unused.


## 6BM. M210 native journal-edge binding validation (2026-12-14)

- Source audit found that the portable C/O/S coordinator validated each supplied journal transition independently, but did not validate the four transition edges as one coherent branch from the same journal head.
- Hardened `ValidBinding()` so the pre-intent manual-review transition must branch from the intent's expected previous snapshot; completion and post-intent manual-review transitions must both branch from the intent's next snapshot; and the two alternative successor snapshots must be distinct from the forward successor.
- Added four host regression cases for stale/mismatched completion, pre-intent manual, post-intent manual, and duplicate completion/manual successor bindings. Each requires rejection before lock verification or filesystem I/O.
- Commits: coordinator `144a85eb5324dc2ad54106101333981b461f62c4`; tests `2df9f981cd1fa0b57373d14adfed115fb722bc7f`.
- Verification: source and regression tests committed, NOT EXECUTED. Full native host runner, Android JNI/Kotlin integration and iOS adapter remain pending. This does not enable any restore mutation path.


## 6BN. M210 journal branch snapshot collision rejection (2026-12-14)

- Follow-up review of the new journal-edge validation found two additional invalid bindings: the pre-intent manual-review successor could reuse the forward completion snapshot, or reuse the post-intent manual-review successor.
- Hardened `ValidBinding()` to require these branch successor snapshots to remain distinct.
- Added two host regression cases. Both require rejection before caller-lock verification or filesystem I/O.
- Commits: coordinator `c988e93111e75e1b1174bcab399d15a9bbe5e5aa`; tests `95cea783a03baa1e6b59ead7c596a3c150cf8a39`.
- Verification: committed, NOT EXECUTED. No full native host runner or platform build is claimed.


## 6BO. M210 stale-head recovery snapshot rejection (2026-12-14)

- Continued pairwise audit of all four exact journal successor snapshots found a stale-head collision: the post-intent manual-recovery successor could equal the pre-intent expected journal head.
- Added a binding guard rejecting this rewind-shaped snapshot and a host regression case that requires rejection before lock verification or filesystem I/O.
- Commits: coordinator `9f4c55a4c14f7f216dd1dfb076691c0573cf0110`; regression test `7ff4a66f9495d486af3edd6ef0c1978f61d5f2f0`.
- Verification: source and test committed; test NOT EXECUTED. No full native host or platform validation is claimed.


## 6BP. BUG-050 production C/O/S lock-bridge integration audit (2026-12-15)

- Audited the current Android MainActivity, iOS AppDelegate, Dart lock wrappers, C++ C/O/S core, Dart capability contract and state-machine specification.
- Confirmed that Android has MethodChannel acquire/release methods, but its held-lock descriptor verification helper is private, unused and read-only; there is no production C/O/S transaction entry point in MainActivity. The C++ core remains injected-operations orchestration without a production JNI filesystem adapter/invocation.
- Confirmed that iOS has MethodChannel acquire/release methods but no corresponding held-lock descriptor verification bridge or C/O/S transaction invocation in AppDelegate.
- The inspected Dart wrappers and relevant adapter/capability/recovery files do not reference either platform lock wrapper. This is a scoped source audit, not an exhaustive repository-wide search claim.
- The capability contract remains fail-closed: native adapter implemented=false, Android/iOS verified=false, and all mutation capabilities=false. The C/O/S state-machine specification independently records that no production coordinator enforces the full lock-held sequence.
- Added BUG-050 to docs/BUG_REGISTER.md as a P0 M210 release blocker.
- Next engineering sequence: (1) define the shared production coordinator boundary; (2) implement Android JNI filesystem operations against the exact already-held Kotlin lock descriptor; (3) implement iOS Darwin operations and descriptor identity verification; (4) connect durable journal binding and caller lock disposition; (5) inject failures through the exact production coordinator on both platforms; (6) execute host/JVM/NDK/Darwin and device gates.
- Verification: source inspection and documentation update only. No production source changed, no tests/builds executed, and no capability flag was enabled. PR #1 remains OPEN/DRAFT/UNMERGED; GitHub Actions remain unused; M211 must not start.


## 6C. BUG-049 iOS release-path correction (2026-12-15)

- Added a production-shared Swift helper, `RestoreHeldProfileTransactionLockReleaseCoordinator`, in `ios/Runner/AppDelegate.swift`. The production release method now performs unlock -> close -> ownership-map removal in strict order.
- An unlock failure prevents close and ownership removal. A close failure prevents ownership removal. The close operation is not retried because descriptor state after a failed close can be ambiguous and a retry risks acting on a reused descriptor.
- Registered three host fault-injection cases against the exact helper block extracted from production source: successful ordering, unlock failure retention, and close failure retention/no retry.
- Local focused Swift compile/run passed: `3 iOS held-lock release fault-injection tests passed`. This validates the extracted helper logic only. The repository host runner, full iOS host suite, Darwin/iOS Simulator build, iOS device behavior, and acquisition cleanup have not yet been run or verified.
- BUG-049 remains OPEN / PARTIAL FIX / NOT DEVICE VERIFIED. Android acquisition cleanup and both-platform acquisition lifecycle fault injection remain outstanding.


## 6D. BUG-049 iOS acquisition-failure ownership retention (2026-12-15)

- Reworked iOS held-lock ownership into a reference record carrying explicit lifecycle state: whether the OS lock is still held, whether descriptor close has been attempted, and whether the descriptor is known closed.
- Every failure after descriptor open now enters the same injected cleanup coordinator. If unlock fails, the lock and descriptor are retained in the in-process ownership map. If close fails or its result is ambiguous, the map entry is retained and close is never retried. The original acquisition error remains the reported error.
- The explicit release operation can safely resume a previously failed unlock, but it refuses to retry an ambiguous close. Ownership is removed only after the descriptor is known closed.
- Added four host fault-injection cases for unlock failure retention, close failure/no retry, successful acquisition cleanup, and safe resumption after unlock failure. Registered the exact production helper block in the iOS host test runner.
- Local Swift compiler harness passed the corresponding lifecycle cases. The full repository iOS host runner, exact newly added test executable, Darwin/iOS Simulator build and device tests have not yet been run. Do not interpret this focused harness as a complete iOS verification.
- Android acquisition cleanup remains unresolved. BUG-049 remains OPEN / PARTIAL FIX / NOT DEVICE VERIFIED. Do not enable restore mutation or mark M210 complete.


## 6E. BUG-049 Android acquisition-failure ownership retention (2026-12-15)

- Added a stateful Android lock lifecycle coordinator and connected it to `MainActivity.acquireProfileTransactionLock()` and `releaseProfileTransactionLock()`.
- The lifecycle tracks whether the OS lock remains held, whether close has been attempted, and whether descriptor closure is known. Failed unlock retains the lock/stream and ownership map entry; a later release may retry unlock. Failed close retains ownership and is never retried.
- Post-open acquisition validation, lock acquisition, path identity revalidation and directory sync now share a guarded cleanup path. The original acquisition error is preserved even if cleanup is also ambiguous.
- Added four Kotlin fault-injection tests against the lifecycle helper.
- Local standalone Kotlin harness result: four lifecycle behavior cases passed. This is not the repository JUnit suite, Gradle test task, Android APK build or device/cross-process test.
- Follow-up correction: `FileOutputStream(lockFd)` construction is now guarded. If it fails after `Os.open`, the raw descriptor is closed once; a failed close retains a raw-descriptor ownership record with no stream wrapper and cannot enter the native transaction path. The ambiguous close is never retried.
- BUG-049 remains OPEN / PARTIAL FIX / NOT DEVICE VERIFIED. No restore mutation or M210 sign-off.


## 6F. BUG-049 Android raw descriptor construction failure (2026-12-15)

- Guarded the `FileOutputStream(lockFd)` constructor immediately after `Os.open`.
- On wrapper-construction failure, attempt one raw `Os.close(lockFd)`. If close fails, retain an ownership record in the held-lock map with `stream=null`, `lock=null`, and the lifecycle marked close-attempted. The record blocks transaction-ID reuse and cannot pass the native held-lock verification path.
- Added a fifth fault-injection test covering failed wrapper construction followed by ambiguous raw descriptor close.
- Local standalone Kotlin harness result: five lifecycle cases passed. The harness used a minimal JUnit-compatible runner and the lifecycle/test logic; it is not the repository Gradle/JUnit task.
- Repository Gradle tests, Android compilation, JNI integration, device behavior and cross-process exclusion remain unverified. BUG-049 remains open pending those gates.


## 6G. BUG-050 legacy restore fail-closed containment (2026-12-15)

- Reconfirmed that the production restore screen still invokes the legacy `BackupRestoreCommitCoordinator`, not the new native C/O/S directory transaction core. The legacy implementation performs path-based receipt-directory operations and compensation, so it must not remain executable while M210 durability is incomplete.
- Added `lib/core/backup/restore_destructive_execution_gate.dart`. Its compile-time `enabled` constant is false; there is deliberately no runtime, UI or caller override.
- The first statement in `BackupRestoreCommitCoordinator.commit` now requires this gate. The old restore path therefore stops before any filesystem or database mutation on Android and iOS.
- Added `test/core/backup/restore_destructive_execution_gate_test.dart` to assert the gate is disabled and throws. The test has not been executed; no Flutter test/analyzer/build result is claimed.
- This is containment only. It does not implement or wire Android/iOS C/O/S adapters, does not make restore available, and does not close BUG-050. Keep restore disabled until the exact production coordinator and all cross-platform fault-injection/build/device gates are verified.


## 6H. BUG-050 C/O/S core fault-boundary coverage extension (2026-12-15)

- Extended `tools/native_inspector_host_tests/restore_receipts_directory_transaction_core_test.cpp` with a deterministic inspection-call failure seam.
- Added failure cases for the post-preservation inspection, selected-directory promotion, post-promotion inspection, and completion-journal append.
- Each case asserts the expected directory layout, manual-review journal behavior, and whether the caller-held profile lock may be released or must remain held.
- This expands host-test source coverage of the portable C/O/S orchestration core only. It does not test a production filesystem adapter, JNI/MethodChannel wiring, Darwin adapter, or real on-disk fault injection.
- The host test runner has NOT been run in this environment. No test/build success is claimed. BUG-050 remains OPEN and destructive restore remains disabled.


## 6I. BUG-050 production C/O/S adapter integration audit (2026-12-15)

- Re-read the live Dart compensation journal protocol and preservation executor, Android MainActivity/JNI bridge, iOS AppDelegate/Darwin bridge, portable C/O/S core, and native capability contract on the active branch.
- Confirmed the Dart compensation journal is a broader transaction state machine (database preservation, receipt preservation, selected receipt/database installation, verification and separate rollback transitions). The C/O/S core handles only the selected receipts-directory replacement and requires a selected directory S.
- The current preservation executor produces a staged database file and an MMMRCPT1 receipt-bundle file. It does not itself produce the selected extracted receipt directory S required by C/O/S. The extraction output must be traced and explicitly bound before invoking the native coordinator.
- Android exposes journal and per-file promotion methods, but the held-lock descriptor verifier is private/unused and no JNI directory mutation adapter exists. Its existing per-file promotion is hard-link plus unlink, not no-replace directory rename; capability remains false.
- iOS exposes journal and per-file promotion methods, but has no held-lock descriptor verification bridge or directory transaction invocation. Its `renamex_np(RENAME_EXCL)` is currently used for a regular file, not the C/O/S directory transaction. Recursive tree enumeration remains path-based.
- The journal's own process lock is separate from the profile transaction lock. The production C/O/S operation must verify and use the already-held profile lock descriptor continuously, never acquire a second lock.
- Added `docs/M210_PRODUCTION_COS_ADAPTER_INTEGRATION_AUDIT.md` with the confirmed source facts and exact implementation order. This is a source audit, not implementation or runtime verification.
- No test/build/device result is claimed. Keep `RestoreDestructiveExecutionGate.enabled = false`, all native capability flags false, and M210 open. PR #1 remains draft/unmerged.


## 6J. BUG-050 selected receipt staging handoff trace (2026-12-15)

- Traced the selected-backup path through `BackupRestoreStager.stage`: authenticated archive entries are written under Dart temporary `restore_<profileId>.stage`; the selected receipt subtree is materialized as `private_receipts/<profileId>/...`.
- This is not the native staging root/name expected by the C/O/S core. The native platform bridges already expose `syncExtractedReceiptTree` for a generated `<stem>_receipts_extracted` direct child in native staging, but the selected backup restore flow does not create or sync such a directory.
- The preserved-live receipt artifact is a different object: `MMMRCPT1` serialized bundle promoted to `<transaction>_live_receipts.ready`. It is not a directory and cannot be passed as C/O/S selected S.
- Added the exact handoff gap and bounded staging requirements to `docs/M210_PRODUCTION_COS_ADAPTER_INTEGRATION_AUDIT.md`. Do not pass Dart temp paths or bundle files to C/O/S and do not introduce a path-based fallback.
- No source implementation or test/build result is claimed in this sub-step. Destructive restore remains gated off.


## 6K. BUG-050 correction: existing selected-generation staging components found (2026-12-15)

- Recursive branch-tree inspection found existing `RestoreCompensationSelectedGenerationStagingAdapter`, `RestoreCompensationSelectedReceiptsArchiveExtractionStager`, and `RestoreCompensationSelectedReceiptsNativeDurabilityVerifier`, plus multiple preparation/authorization/readiness/preflight layers. Earlier 6J wording that no extraction stager/decoder existed was incomplete and is superseded.
- These are separate Dart components, not a completed production flow. The active `profile_restore_recovery_screen.dart` does not import or invoke them.
- The selected-generation staging adapter copies a supplied MMMRCPT1 archive; the producer that binds/builds this archive from the authenticated selected receipt directory still needs source proof. The extraction stager and native durability verifier are separate calls, with no production orchestrator binding their reports to one transaction/profile/choice/journal head.
- Existing focused tests inspected are source/report contract tests, not an end-to-end temporary-directory plus MethodChannel test of the complete staging chain. No tests were run in this audit.
- Next: prove the archive producer; add a single non-mutating orchestrator over the existing components and bind all evidence; add functional extraction/MethodChannel tests; then implement Android JNI and iOS Darwin C/O/S mutation adapters. Keep destructive restore disabled and M210 open.


## 6L. BUG-050 selected MMMRCPT1 archive producer (2026-12-15)

- Added `lib/core/backup/restore_compensation_selected_receipts_archive_builder.dart` to serialize the selected receipt directory in the exact MMMRCPT1 format expected by the existing extraction stager.
- The builder requires the precomputed selected-generation receipt fingerprint, verifies count/total bytes/manifest before writing, hashes each file while copying, then recomputes the source inventory after writing. It rejects stale source evidence and output paths inside the source tree.
- Output is exclusive and staging-only. Partial output is retained on failure; an ambiguous output close is not retried. No canonical mutation, journal append, rollback, unlock or cleanup is exposed.
- Added functional temporary-directory test source for exact archive bytes, mismatched source fingerprint and output-path overlap rejection.
- This closes the archive serialization component gap only. It is not yet wired into recovery UI/orchestration and does not establish the six-snapshot journal binding, native fsync, extraction, Android JNI or iOS Darwin C/O/S integration.
- Flutter tests, formatter, analyzer, repository test suite and Android/iOS builds were NOT run. Keep the destructive gate disabled and M210 open. PR #1 remains draft/unmerged; GitHub Actions remain unused.


## 6L. BUG-001 existing-install Backspace regression strengthening (2026-12-15)

- Re-audited the active Master Password lock screen and existing regression test before continuing M210. The prior existing-install erase/retype test injected replacement values through `TestTextInput.updateEditingValue`; it did not send a Backspace keyboard event.
- Added a separate test through `AppSessionGate` with an existing configured credential and existing profile registry. It sends `LogicalKeyboardKey.backspace`, asserts the resulting controller value, replaces the password, and checks show/hide preservation.
- The production code was not changed in this step because source inspection did not establish a new production defect. This test is not a physical Pixel 6 Pro IME reproduction. Flutter test/analyzer/format and Android/iOS builds remain unrun in this environment.
- Priority follows the repository's active release rule: repair/reproduce P0/P1 user workflows alongside M210, without starting M211. BUG-001 remains open until real Flutter regression and Pixel 6 Pro device verification pass.

## 6M. Selected-generation archive/staging orchestration boundary (2026-12-15)

- Added `lib/core/backup/restore_compensation_selected_generation_staging_orchestrator.dart`.
- Phase A connects selected receipt archive build -> native private staging of database and archive -> final integrity verification -> evidence binding to the exact explicit choice and five-snapshot preservation journal.
- Phase B accepts only a matching prepared receipts envelope, then connects MMMRCPT1 extraction -> native receipt-tree durability verification. It checks the same profile, transaction, plan digest, staged archive identity, canonical receipt path, staging root and next journal-intent digest across the boundary.
- Native durability capability is checked before creating the archive, so a platform lacking native file/directory sync does not create a new archive first. The existing staging adapter repeats capability checks before copying/syncing stage files.
- Added a fail-closed test for blocked readiness: no native channel call is allowed. This test is source-added only; no Flutter test/analyzer/formatter or Android/iOS build has run.
- Not yet integrated into `ProfileRestoreRecoveryScreen`; no canonical mutation, journal append, rollback, unlock or cleanup capability was added. This is an orchestration evidence boundary, not a completed restore path. Continue with integration and fault-injection coverage before considering M210 acceptance.

## 6N. Recovery-screen selected-generation staging integration (2026-12-15)

- Connected the existing `ProfileRestoreRecoveryScreen._reviewCompensationGeneration` flow to the selected-generation staging orchestrator. This continues the same M210 branch and PR; no new milestone or project was created.
- After the five-snapshot preservation completes, the screen now authenticates the preserved database and MMMRCPT1 bundle, extracts/authenticates its receipts into an isolated temporary evidence directory, and reconciles the authentication report with the preservation plan, executor receipt and complete five-snapshot journal.
- The user-selected candidate is authenticated again after preservation. A separate profile-bound typed confirmation and risk acknowledgement are required before preparing the selected-generation protocol and invoking `stageAndBind`.
- The installation gate's fresh-evidence callback re-authenticates the selected pair, fingerprints its current database/receipt tree, re-authenticates the preserved live artifacts into a fresh isolated evidence directory, and re-reads the five journal snapshots. The fresh readiness and journal evidence are passed to protocol preparation and staging, not the earlier snapshots.
- The recovery marker card now displays readiness reconciliation and selected staging hashes/evidence binding. Cancelling the second authorization leaves the completed preservation/readiness evidence visible; it does not proceed to selected staging.
- This integration ends at verified selected database/archive staging and evidence binding. It does NOT call the orchestrator's extraction/durability phase: that phase requires a separately authorized preparation tied to the six-snapshot installation-intent boundary. No sixth snapshot is appended here.
- No canonical database/receipt replacement, rollback, profile unlock or cleanup was added. Keep `RestoreDestructiveExecutionGate.enabled = false`.
- Source commits: `bdedd3385fc3b5ae34d11188519ab1ef60849fe8`, `0de46fc4ada65940a0f88c3dd5284678c966b492`, and `a0267a3317d96443f5ea2543a6b79e84fcf4d2f7`.
- Verification status: NOT RUN. Flutter/Dart SDK is absent in this work environment; no formatter, analyzer, Flutter tests, Android build, iOS build or device test is claimed. The existing orchestrator test only covers blocked readiness and no native call; integrated happy-path, mismatch and fault-injection tests remain required.
- Next: add focused integration tests around the actual recovery-screen orchestration and both phases of the orchestrator; inspect and correct any formatter/analyzer/test failures on a Flutter-capable Codemagic build; then implement and test Android JNI and iOS Darwin production C/O/S adapters. BUG-050 remains OPEN / P0 / M210 RELEASE BLOCKER. PR #1 remains draft/unmerged. GitHub Actions remain unused.

## 6O. Android APK build isolation and retained pre-build diagnostics (2026-12-15)

- Added a dedicated Codemagic workflow, `my-money-manager-android-apk-only`, to build the Android debug APK without making iOS Simulator success a prerequisite for Android artifact delivery.
- The workflow invokes the existing `scripts/verify_flutter.sh --android` entry point. That script runs the repository's independent host/tooling checks, resolves Flutter dependencies, runs Dart formatting, full-project analysis and Flutter tests, and only then proceeds to Android Gradle unit tests and APK compilation. Any failed pre-build check blocks the APK stage.
- The workflow retains the full command output as `android-apk-verification.log` and declares the APK artifact separately. The exit code is written into the retained log.
- This is a pipeline configuration change only. It has **not** been run on Codemagic. No new Flutter format/analyze/test result, Gradle test result, APK, installation result or device verification is claimed.
- GitHub Actions remains prohibited for this project and was not triggered.
- The previous combined Android+iOS workflow remains available; this new workflow is the intended path when the user's immediate goal is to obtain and inspect an Android APK.
- Next verification gate: run the dedicated workflow once on the exact active branch HEAD, inspect the retained log from the first failing check (if any), fix that root cause, and rerun only after local/available checks confirm the correction. Do not request an APK build while the pre-build gates are red.

### 6O follow-up: wire the Android read-only configuration preflight into the actual build path

- Audit found that `tooling/android_build_preflight.py` and its Python tests existed, but `scripts/verify_flutter.sh --android` did **not** execute the preflight. Merely having a preflight test file did not mean Codemagic was checking Android application ID, manifest notification declarations, wrapper files, SDK path, ADB and Java before Gradle.
- Updated `build_android()` to run the preflight after `ensure_android_wrapper` (so a missing wrapper can be generated from the pinned Flutter SDK template first), and before `:app:testDebugUnitTest` and `flutter build apk --debug`.
- Added a regression assertion that guards this order: wrapper preparation -> read-only Android preflight -> Gradle unit tests -> APK build.
- Source changes are committed, but the Python regression test has not been executed in a repository checkout. Codemagic has not been run. No preflight pass, Gradle pass or APK is claimed.

### 6O follow-up: repair false failure in native host-runner regression and aggregate Swift suites

- The native C++ host runner defines seven independent compile/run suites, while its failure-injection regression expected six compile attempts and five executable attempts. That stale count would make the pre-build regression fail despite the runner reaching every suite. Corrected the expected counts to seven compile attempts and six executable attempts (one injected compile failure).
- The Swift host runner previously used global `set -e` across four independent test executables. A runtime failure in an early executable prevented later Swift suites from running. It now records compile/runtime failures, continues the remaining independent suites and exits nonzero after all attempts.
- Added `tools/ci_tests/test_swift_host_runner_aggregates_failures.sh`, which injects one Swift compile failure and one runtime failure and checks all four compile attempts and the three executable attempts. The shared pre-build script now runs this regression and includes it in shell syntax validation.
- These are source-level corrections. Neither regression script nor the full Python/Flutter test suites has been executed in this environment. No green CI or APK is claimed.



### BUG-051 follow-up: incomplete Gradle wrapper repair (2026-12-16)

- **Finding:** The Android wrapper repair path checked for the wrapper script and JAR, but not `gradle-wrapper.properties`. When either checked file was missing, it regenerated the script and JAR but did not restore the properties file. The subsequent preflight would then fail even though wrapper repair had been attempted.
- **Fix implemented:** Wrapper readiness now requires all three files. The repair path copies the pinned Flutter template's `gradle-wrapper.properties` alongside the wrapper script and JAR.
- **Regression guard:** Added a source-contract test asserting the three-file readiness condition and properties-file copy.
- **Verification:** Source edits only. The Python test, shell syntax checks, Gradle wrapper execution and Codemagic build have NOT RUN. No build success is claimed.


### BUG-051 follow-up: Android SDK component readiness checks (2026-12-16)

- **Finding:** The Android preflight only checked that the SDK root directory existed. The app Gradle configuration explicitly requires compile SDK 36 and CMake 3.22.1, and its Android plugin configuration requires an NDK package. An incomplete SDK root could therefore pass preflight and fail later during Gradle configuration/build.
- **Fix implemented:** Added read-only checks for `platforms/android-36`, `cmake/3.22.1`, and at least one installed `ndk/<version>` package (or legacy `ndk-bundle`). Updated the complete mock-SDK fixture and missing-SDK assertions.
- **Verification:** Source changes only. Python tests and real Codemagic SDK inventory have NOT RUN. The NDK version is not asserted against Flutter's resolved `flutter.ndkVersion`; this check confirms package presence only.


### BUG-051 follow-up: exact Flutter-selected Android NDK preflight (2026-12-16)

- **Finding:** The prior SDK check accepted any NDK folder, while `android/app/build.gradle.kts` explicitly sets `ndkVersion = flutter.ndkVersion`. A machine with only an older NDK could incorrectly pass preflight.
- **Fix implemented:** Preflight now reads the `ndkVersion` constant from the Flutter Gradle extension belonging to the Flutter executable selected on PATH, then requires that exact version under `ANDROID_HOME/ndk`. Legacy `ndk-bundle` is accepted only when its `source.properties` revision exactly matches.
- **Regression coverage added:** Complete mock SDK uses NDK 28.2.13676358; a mismatch fixture with NDK 27.0.12077973 must fail.
- **Verification:** Source edits only. Python tests, Flutter source-tag comparison, Codemagic SDK inventory and builds have NOT RUN. The preflight intentionally reads the selected SDK's own version rather than hardcoding a version inferred from Flutter master.


### BUG-051 follow-up: protect existing iOS native files during scaffold generation (2026-12-16)

- **Finding:** The iOS build path generates `Runner.xcodeproj` when absent. The recovery journal and Darwin filesystem adapters are implemented in the existing `ios/Runner/AppDelegate.swift`; a scaffold operation must not be allowed to replace tracked Runner source or app resources with template files.
- **Fix implemented:** Before `flutter create`, preserve the existing `ios/Runner` tree, the iOS 15 Podfile, and tracked `ios/Flutter/AppFrameworkInfo.plist`. Restore these files over the generated scaffold after success, and also restore them if scaffold generation fails. Generated project files remain available.
- **Regression guard added:** Source-contract test checks preservation and restoration paths. A second test checks exact NDK extraction from the Flutter SDK's Gradle extension.
- **Verification:** Source-only. Python tests, shell syntax, Flutter scaffold generation and iOS Simulator build have NOT RUN. BUG-051 remains open pending execution on the pinned Codemagic environment.


### 6AQ. BUG-050 production build-boundary audit correction (2026-12-16)

- Re-inspected the exact Android production native build graph and both platform channel registrations at branch HEAD `3b6b83b297e2c0899d5cca24245d7cffd7511625`.
- **New concrete finding:** `android/app/src/main/cpp/CMakeLists.txt` compiles only `restore_fs_inspector.cpp`. The selected-receipts C/O/S coordinator in `restore_receipts_directory_transaction_core.h` is not included by that translation unit, is not listed in CMake, and has no JNI entry point. Its host test source therefore does not mean the coordinator is present in the Android production shared library.
- Android `MainActivity` has a private held-lock descriptor duplication helper and a private read-only C/O/S inspection helper, but neither is called by a production transaction entry point or exposed as a transaction method-channel operation. The existing registered channel exposes lock acquire/release and durable journal operations separately; there is no single lock-held C/O/S operation.
- iOS `AppDelegate.swift` registers the same separate lock/journal/file-staging operations. Its existing `renamex_np(RENAME_EXCL)` path is for staged file promotion, not the required whole receipts-directory C/O/S transaction. No iOS C/O/S coordinator invocation is registered.
- **Implementation consequence:** Do not mark the C++ core as Android-integrated based on its header or host tests. The next source implementation must add a production JNI adapter translation unit to CMake, use the exact already-held Kotlin lock descriptor, reuse the existing durable journal append path, and expose one synchronous operation whose lock disposition is handled by Kotlin. iOS must implement its own matching Darwin adapter and invoke the same transaction semantics.
- This was a read-only source audit and plan correction. No production source or tests were changed or executed. No Android/iOS build or device result is claimed. BUG-050 remains P0/OPEN; all destructive restore capabilities remain disabled; PR #1 remains draft/unmerged; M211 remains blocked.


### 6AR. Correction: Android read-only C/O/S probe already performs recursive tree inspection (2026-12-16)

- **Correction to the prior source-audit note:** A follow-up read of the complete `android/app/src/main/cpp/restore_fs_inspector.cpp` shows that the existing private JNI probe already calls `money_manager_receipts_tree_inspection::InspectTreeAt` for canonical C, preserved O and selected S. It sets evidence slot 21 (`fullTreeSafe`) to true only when all three recursive inspections succeed. The prior statement that slot 21 was always false / native tree enumeration absent was incorrect because the earlier inspection stopped before the end of the JNI method and relied on stale design text.
- **What remains missing:** The 22-slot result is not decoded into the shared C++ coordinator's `Inspection` by a production `Operations::Inspect` adapter; the read-only JNI wrapper is unused; there is still no production lock-held C/O/S transaction entry point, no no-replace directory rename adapter, and no integrated journal callback.
- **Action:** Corrected `docs/M210_ANDROID_RECEIPTS_DIRECTORY_JNI_ADAPTER_DESIGN.md` to distinguish existing recursive read-only evidence from missing transaction integration.
- **Verification:** Read-only source inspection and documentation correction. No code or tests were executed. This correction does not change BUG-050's P0 status or enable any destructive restore path.


### 6AS. Android C/O/S JNI evidence decoder slice (2026-12-16)

- Added `restore_receipts_inspection_evidence_core.h`, a JNI-independent decoder for the existing 22-slot read-only C/O/S inspection result. It maps only validated directory/missing entries and pinned parent identities into the coordinator's `Inspection` structure.
- Decoder rejects null/truncated arrays, unsuccessful JNI status, inconsistent parent filesystem identities, invalid device/inode values, non-directory mode for directory entries, symlink/special/unknown entries, and missing recursive-tree/revalidation flags.
- Wired the decoder into the existing JNI read-only probe as an internal evidence-layout consistency check. A malformed or inconsistent successful result is downgraded to an error and clears `fullTreeSafe`.
- Added six focused host test groups and registered the test in `tools/native_inspector_host_tests/run_host_tests.sh`.
- **Not verified:** no C++ compiler or Android NDK build was run in this environment; the host suite has not been executed. GitHub combined status returned no status entries for this commit. Kotlin/NDK compilation, Bionic compatibility and device tests remain outstanding.
- **Boundary:** this is evidence decoding and fail-closed validation only. It does not invoke `Run(Operations&, Binding)`, implement rename operations, append the restore journal, expose a MethodChannel method, or authorize destructive restore. Restore remains disabled.

### 6AT. Android rename preflight identity hardening (2026-12-16)

- The lock-held JNI rename primitive now requires canonical and staging parents to match the exact device/inode identities returned by the preceding read-only inspection, and requires both parents to remain on the same filesystem.
- It verifies that each opened parent descriptor is still reachable through its fixed Context-root namespace edge. Those edges are rechecked immediately before the atomic rename.
- The held lock descriptor is compared with the generated lock-file entry and the named lock edge is rechecked immediately before mutation.
- The source directory must match the exact inspected device/inode identity. Destination remains no-replace.
- Extracted parent-pair, namespace-edge and source-identity predicates into JNI-independent restore_receipts_rename_preflight_core.h; added a focused host test covering identity substitution, cross-device parents, non-directory source and symlink namespace edges. Registered the test in the native host runner.
- **Verification:** Source changes and host test registration only. The focused test and complete runner have NOT RUN. Android NDK/Kotlin compilation and device fault-injection tests have NOT RUN. This is still an isolated rename primitive, not the integrated C/O/S transaction. Restore remains disabled.

### 6AU. Android C/O/S JNI coordinator source integration (2026-12-16)

- Added the CMake-built JNI adapter that instantiates the shared C++ transaction coordinator and binds it to the current Android Activity's private lock, inspection, durable journal and directory rename helpers.
- Added a private Kotlin wrapper and journal transition schema validation. No Flutter MethodChannel entry point has been exposed; the helper is not yet reachable from application UI/Dart.
- Added ProGuard keep rules for JNI-resolved private callbacks.
- **Verification:** source integration confirmed on branch; Android NDK/Kotlin compilation and device tests not run. No APK is claimed.

### 6AV. Android coordinator-to-rename identity handoff correction (2026-12-16)

- A source audit found the coordinator's previous inspection identities were not passed into the Kotlin rename callback. The Kotlin helper performed its own fresh inspection and could otherwise act on a different parent generation.
- Fixed the bridge to pass the exact canonical-parent, staging-parent and source directory device/inode identities from the last coordinator inspection. Kotlin requires its fresh inspection to match all six values; native rename checks those exact identities again; the JNI adapter checks returned parent identities.
- **Verification:** source-level argument-flow review and a focused equivalent C++ predicate test compiled and passed locally. The full committed host runner, Android NDK/Kotlin compile and device fault-injection have not run.

### 6AW. Corrected M210 platform source audit and remaining release gates (2026-12-16)

- The source audit now records Android's lock-held, descriptor-relative, same-filesystem, no-replace directory transaction adapter as present in the checked-in source.
- iOS still has only the profile lock, durable journal and file-level exclusive promotion primitives; it does not yet have a whole-directory C/O/S transaction adapter.
- Android source integration is not runtime verification. The top-level Kotlin transaction wrapper remains private/unused, and no Flutter MethodChannel exposes destructive execution.
- Both Android and iOS builds, full host regression, device fault-injection, verified release artifacts and platform parity remain acceptance gates. Restore remains disabled and M211 remains blocked.

### 6AX. iOS C/O/S transaction semantics and fault-injection host coverage (2026-12-16)

- Added a platform-neutral Swift `RestoreReceiptsDirectoryTransactionCoordinator` to `AppDelegate.swift`, matching the shared C++ operation order: verify caller-held lock, inspect C/O/S, append exact install intent, preserve canonical C as O, sync, re-inspect, promote selected S to C, sync, final inspection, and append completion.
- Added exact identity continuity checks for the two parent directories and old/selected directory generations. The result carries explicit `callerMayRelease` / `callerMustRetain` disposition.
- Added failure-injection host cases for successful ordering, lock failure, unsafe preflight, ambiguous intent append, rename failure, parent identity substitution, completion append uncertainty, invalid binding and manual-marker failure. The iOS host runner extracts the production coordinator block directly from `AppDelegate.swift`.
- **Local verification:** compiled a host copy of the Swift transaction coordinator with Swift on Linux and ran seven focused scenarios successfully. This was not the repository's complete iOS host runner and does not compile the Darwin-specific AppDelegate.
- **Still missing:** the concrete Darwin `openat`/`fstatat`/tree-inspection/`renameatx_np(RENAME_EXCL)` Operations adapter and a private AppDelegate invocation holding the existing profile lock. iOS C/O/S transaction remains unimplemented at the filesystem layer; build and device tests remain outstanding.

### 6AY. iOS Darwin C/O/S operations adapter and private held-lock wrapper (2026-12-16)

- Added `DarwinRestoreReceiptsDirectoryOperations` to AppDelegate. It pins the fixed Documents/private_receipts and Application Support/RestoreStaging directories, verifies namespace edges, checks the held profile lock descriptor against its named lock file, and recursively inspects C/O/S using descriptor-relative no-follow operations with bounded traversal.
- Both directory moves use Darwin `renameatx_np(RENAME_EXCL)` and compare expected source plus parent identities. Source and destination parent directories are fsynced after each move, with final identity reinspection performed by the shared Swift state machine.
- Added a private, non-MethodChannel AppDelegate wrapper. It holds the in-process lock ownership guard during the synchronous transaction, validates the exact five journal states, uses the existing durable journal append method, and returns lock disposition without releasing the profile lock.
- **Verification:** source-level integration only. Darwin/iOS compilation, checked-in Swift host runner, iOS Simulator/device testing, and full Android/iOS parity tests are not yet executed. The adapter is not runtime-verified; do not enable restore.

### 6AZ. iOS pre-rename tree reinspection hardening (2026-12-16)

- A final source audit found that the Darwin adapter rechecked the source directory's top-level device/inode immediately before `renameatx_np`, but did not repeat the recursive no-follow tree inspection after the coordinator's earlier phase inspection.
- Added a fresh full `inspectEntry` pass immediately before each directory rename and require its identity to match the coordinator-provided source identity. The top-level `fstatat` identity check is then repeated immediately before the atomic no-replace rename.
- **Verification:** source diff reviewed only. Darwin compilation and filesystem fault-injection remain pending; this hardening does not change runtime capability flags or restore safety gates.
