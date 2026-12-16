# My Money Manager: Permanent Bug Register

**Repository:** `hirenmodi1008/MyMoneyManager`  
**Active branch:** `m210-native-fault-injection-foundation`  
**Current milestone:** M210  
**Last updated:** 2026-12-10

**Permanent CI restriction:** GitHub Actions must not be enabled, manually dispatched, re-run or used for this project because of the user's payment/billing constraint. Use Codemagic as the intended hosted verification platform only when approved and available. Do not spend build minutes on repeated diagnostic runs when known failures can first be inspected and fixed locally.


This is the durable defect register. Keep every user-reported defect, reproduction detail, code evidence, root-cause hypothesis, fix, test and device result here. Never delete a defect because it is inconvenient. If duplicate reports are merged, retain both report dates/symptoms.

## Status definitions

- **REPORTED:** User reported; not independently reproduced.
- **INVESTIGATING:** Source/runtime investigation started.
- **REPRODUCED:** Exact failure reproduced with evidence.
- **FIX IMPLEMENTED:** Code changed; not yet proven by regression test.
- **TESTED:** Relevant regression tests passed.
- **DEVICE VERIFIED:** Affected workflow passed on target device/platform.
- **CLOSED:** Required verification evidence recorded and no known regression.
- **BLOCKED:** Verification cannot proceed; exact dependency must be documented.

Priority:
- **P0 Critical:** Security, first-run access, password, profile/data loss/isolation, or app unusable.
- **P1 High:** Core finance setup and transaction workflows fail.
- **P2 Medium:** Important secondary feature or usability defect.
- **P3 Low:** Cosmetic or low-impact issue.

## User report batch: Android app hands-on testing (2026-12-09)

The user stated that many features are not working in the installed app and described the following specific problems. The reports below are preserved as reported. None is marked reproduced or fixed without evidence.

### BUG-001: Master Password erase/retype restores deleted characters

- **Priority:** P0 Critical
- **Status:** FIX IMPLEMENTED; regression test added but not executed; DEVICE VERIFIED not established
- **Platform:** Android (user's Pixel 6 Pro is the known target device; exact build to confirm)
- **User symptom:** On the second/subsequent app launch, while entering the Master Password, the user erases characters and types again, but previously erased characters reappear.
- **Expected:** Text field and controller always represent exactly the characters currently entered. Erased characters must never return.
- **Impact:** User cannot reliably enter password; blocks secure app access.
- **Code areas to inspect:** `lib/features/security/presentation/app_lock_screen.dart`, `lib/features/security/presentation/first_launch_setup_screen.dart`, master credential/session gate, any custom keyboard/autofill/controller listeners.
- **Known source observations:** AppLockScreen uses a persistent TextEditingController and AnimatedBuilder; FirstLaunchSetupScreen has separate password and confirmation controllers. Earlier password regression fixes exist, but do not establish this second-launch issue as resolved.
- **Investigation:** Reproduce with erase/backspace, select-all/delete, retype, show/hide, paste, autofill and keyboard composition. Inspect controller value, selection/composing ranges and widget lifecycle on each input event. Check duplicate listeners and controller synchronization.
- **Required regression:** Widget test that reproduces the exact sequence on subsequent launch and asserts the final controller/text-field value character-for-character. Include password show/hide and focus rebuild.
- **Device gate:** Verify on Pixel 6 Pro with actual Android keyboard.
- **Fix evidence (2026-12-09, branch `m210-native-fault-injection-foundation`):** Existing-install `AppLockScreen` now explicitly requests `TextInputType.visiblePassword` and exposes a stable field key for regression coverage. Added an existing-install widget test that configures a credential, opens the password fallback, erases/retypes, asserts the exact controller value, and checks that show/hide preserves the value. This is a mitigation and regression-test addition, not proof of the reported Android IME root cause.
- **Verification:** Flutter test has not run because the current GitHub Actions run has no executed steps and this environment has no confirmed Flutter SDK. Pixel 6 Pro keyboard test remains outstanding.
- **Closure:** Must pass regression and device test.

### BUG-002: Built-in/default categories missing (including exact TrackWallet category and subcategory parity)

- **Priority:** P1 High
- **Status:** PARTIAL IMPLEMENTATION; exact TrackWallet catalogue not yet sourced or verified; existing generic seed is provisional; tests not executed; DEVICE VERIFIED not established
- **Expected:** Every newly created profile starts with a useful standard income and expense category tree, including common categories familiar to TrackWallet users. User can add their own categories.
- **Impact:** Cannot record normal transactions without manually building the category catalogue.
- **Code areas:** `lib/core/database/finance_schema.dart`, profile database provisioners, database migrations, `lib/features/finance/data/finance_repositories.dart`, `lib/features/finance/presentation/categories_screen.dart`.
**Fix evidence (2026-12-09):** Finance schema version bumped from 18 to 19. New profiles seed a built-in catalogue of 15 stable-ID top-level categories and 15 subcategories (income and expense) after schema creation. Existing v18 profiles receive the same catalogue through the v19 migration. Seeding checks each stable ID before insertion, marks entries as system-owned, and never overwrites existing names, archive state or other user data. Regression tests cover fresh profile seed shape, v18-to-v19 migration, idempotent repeat seed and preservation of an edited/archived seeded row. The names are stored as canonical English labels; Gujarati/Hindi display localization has not been added or verified. Tests are source-added only and have not run.
- **Known source evidence:** Inspected `FinanceSchema.create` creates the categories table but no default-category seed was found in that method. Trace all provisioning and migration paths before concluding no other seed exists.
- **Additional source audit (2026-12-09):** Current `CategoriesScreen` renders a root with its immediate children only; `CategoryRepository.create` rejects a subcategory whose parent is itself a subcategory. The UI therefore currently enforces a single child level. The category query orders by `kind, parent_id, name COLLATE NOCASE` and `list(kind)` orders by `parent_id, name COLLATE NOCASE`, so custom TrackWallet display ordering is not represented. These are confirmed current-source constraints, not proof that TrackWallet supports deeper nesting or a different order. Compare against the user's actual TrackWallet screens/export before changing hierarchy depth or ordering semantics.
- **Public web research (2026-12-09):** The official Google Play listing identifies Trackwallet as package `pw.ninthfi.myincome` and confirms category/subcategory support, but does not publish the complete built-in category catalogue. Public version-history mirrors report: v3.1.0 added long-press drag-and-drop ordering for categories/accounts; v3.4.0 added subcategories under each category; v5.7.1/v5.7.8 added filtering by subcategory; v6.5.0 states budgets continue tracking after category/subcategory conversion and clarifies delete/merge/convert confirmations. Sources: https://play.google.com/store/apps/details?id=pw.ninthfi.myincome and https://apptopia.com/google-play/app/pw.ninthfi.myincome/about (version history mirrored from Play listing). These are feature-history observations, not evidence of the exact default category names or their current default order.
- **Research limitation:** Public marketing screenshots and indexed text found so far do not expose a readable complete Income/Expense default catalogue. Do not present guessed category names as TrackWallet's exact defaults. Continue searching public screenshot/backup/export evidence; use a genuine publicly accessible app data source only if legally and technically available.

- **Direct public screenshot inspection (2026-12-09):** Opened the eight screenshots linked from the exact TrackWallet package page on AppRecs (https://apprecs.com/android/pw.ninthfi.myincome/trackwallet:-budget-&-expenses). Screenshots 0, 2, 4, 5 and 6 were visually inspected. The dashboard/category chart and transaction/quick-entry screens visibly show category labels including Bills, Housing, Food & Drinks, Shopping, Vehicle, Lifestyle, Transport, Entertainment, Healthcare, Other and Sports. Transaction/recurring examples visibly show parent-child pairs: Bills → Mobile; Bills → Subscriptions; Housing → Mortgage & Rent; Shopping → Pets; Lifestyle → Sports; Vehicle → Insurance; Transport → Long distance. Screenshot 5 also shows income labels Gifts and Salary. This is direct visual evidence of labels used in TrackWallet, but the screenshots show example records/analytics, not the full initial default catalogue. Treat names/pairs as observed examples only, and do not assert this is the complete seed list.
- **Parity feature observations from screenshots:** TrackWallet's transaction form exposes category chips for quick selection; transaction history shows parent and subcategory together; category analytics lists category totals. Version history documents drag-and-drop category ordering and subcategory filtering. My Money Manager should audit these workflows as part of parity.
- **Required implementation:** Idempotent, versioned seed operation for new profile databases. Define category names, income/expense kind, parent/child hierarchy, system ownership, stable identifiers and localization display strategy. Do not duplicate on reopen or seed unsafely into existing databases. Preserve user edits and archives.
- **Required tests:** Fresh profile gets expected categories; repeat initialization does not duplicate; migration of existing profile preserves user categories; system/user categories have safe edit/archive rules.
- **Fix evidence:** None.
- **Additional user requirement (2026-12-09):** The user explicitly requires the built-in category and subcategory names, parent-child hierarchy, category type (income/expense), and display ordering to match TrackWallet exactly, not merely provide a generic familiar catalogue. Public TrackWallet app listings confirm that it supports categories and subcategories, but do not publish the complete default catalogue. Therefore the current 15-root/15-child seed must not be represented as an exact match or expanded by guesswork. Obtain a user-provided TrackWallet category-screen capture or a genuine exported/backup sample, document the observed catalogue and version, then implement a versioned migration that preserves existing transactions, user-created categories, renamed/archived rows, and stable IDs. The user has been asked to provide screenshots or an export.
- **Closure:** Run migration/fresh-database tests, verify the seeded categories queried from real SQLCipher DB after fresh install and profile reopen, and confirm Gujarati/Hindi display strategy.

### BUG-003: Manual category creation does not work

- **Priority:** P1 High
- **Status:** FIX IMPLEMENTED; repository regression tests added but not executed; DEVICE VERIFIED not established
- **Expected:** User can add income/expense category and subcategory, then use it in transaction entry.
- **Code areas:** `lib/features/finance/presentation/categories_screen.dart`, `CategoryRepository`, `ProfileAccessScope`, active profile database session.
**Fix evidence (2026-12-09):** `CategoryRepository.create` now rejects blank IDs and names, trims names before persistence, validates that subcategory parents are active top-level categories of the same kind, and rejects case-insensitive duplicate active names within the same parent tree. Same labels remain allowed under different parents or different income/expense kinds. Added `test/features/finance/data/category_repository_validation_test.dart` covering trimming, blank input, duplicate handling, same-name scope and invalid parents. This is repository-layer hardening; it does not yet establish that the installed app's category screen succeeds end-to-end.
- **Known source observations:** UI has Add Category dialog and calls CategoryRepository.create using active profile ID/database handle. This source presence does not prove it works in the user's runtime. The screen throws if no active profile/database is available.
- **Investigation:** Capture exact error text; verify profile/session handle; validate schema version, category constraints, generated ID, kind and parent ID; inspect DB exception and refresh state.
- **Required tests:** Create income and expense roots and subcategories; duplicate/blank names; invalid parent/kind; archive restrictions; persistence after app restart.
- **Fix evidence:** None.
- **Verification:** New repository tests are source-added only and have not run. No Flutter widget test, real SQLCipher persistence test or Pixel 6 Pro flow has run.
- **Closure:** Device creates category and it appears in category list and transaction form after relaunch.

## BUG-004 follow-up: retain profile handle after native close failure (2026-12-09)
- **Priority:** P0.
- **Finding:** `ProfileDatabaseSessionController.closeProfile()` removed a handle from its map before awaiting native close. If native close failed, the handle could remain open in the SQLCipher factory while the session controller lost its reference; `activeProfileId` could still point to a profile with no controller handle. This breaks safe retry and can strand an open native database.
- **Fix implemented:** Keep the handle registered and keep active-profile state unchanged until `handle.close()` succeeds. Coalesce concurrent close requests for the same profile. A full `closeAll()` waits for profile-specific close attempts and retries any handle still registered after a failed close.
- **Regression test added:** Inject one native close failure, assert the handle and active profile remain reachable, then retry and assert all session references clear after success. Test not executed.
- **Status:** FIX IMPLEMENTED, NOT TESTED. Native close failure and concurrent close/lock behavior still require Flutter and platform integration tests. BUG-004 remains open.

## BUG-004 follow-up: factory create/delete preserve handles on close failure (2026-12-09)
- **Priority:** P0.
- **Finding:** The SQLCipher factory's `create()` and `delete()` paths also detached an existing handle from `_openHandles` before awaiting native close. If close failed, the handle became untracked; delete must also never unlink the database file after a failed close.
- **Fix implemented:** Both paths now read the registered handle, await successful close, and remove only the same instance afterwards. A close exception leaves the handle registered and aborts file deletion/creation.
- **Regression guards added:** Source-contract checks cover close-before-remove for both paths and ensure database deletion follows successful close. Not executed.
- **Status:** FIX IMPLEMENTED, NOT TESTED. Native failure injection and real filesystem/SQLCipher lifecycle tests remain required. BUG-004 remains open.

## BUG-004 follow-up: factory closeAll retains handles after native close failure (2026-12-09)
- **Priority:** P0.
- **Finding:** The SQLCipher factory's own `closeAll()` copied registered handles and cleared `_openHandles` before awaiting native close. A native close failure therefore removed the factory's retry reference even though the session controller retained its own handle.
- **Fix implemented:** Factory close now iterates stable map entries and only removes the same registered handle after `handle.close()` succeeds. Failed native closes remain registered for a later close retry. Successful handle callbacks also remove only the matching instance.
- **Regression guard added:** Source-contract test checks registration is retained until close succeeds. Not executed.
- **Status:** FIX IMPLEMENTED, NOT TESTED. Native SQLCipher close-failure/retry must be exercised with the real adapter and on Android/iOS. BUG-004 remains open.

## BUG-004 follow-up: preserve controller handle when lock close fails (2026-12-09)
- **Priority:** P0.
- **Finding:** The earlier retry fix covered `closeProfile()`, but `closeAll()` still cleared every controller handle and active-profile ID before awaiting native close. A native close error could therefore leave the database open while discarding the controller's retry reference.
- **Fix implemented:** `closeAll()` now removes each handle only after its close succeeds, preserves active-profile state while its handle remains open, and does not call factory-wide `closeAll()` after a session-handle close failure (avoids a hidden second close behind the controller). The session lifecycle generation still invalidates delayed opens, which close their late handles when they return.
- **Regression test added:** Inject one close failure during lock, assert the active handle remains reachable, then retry lock and assert state clears. Test not executed.
- **Status:** FIX IMPLEMENTED, NOT TESTED. Validate pending native opens, concurrent lock/profile-close, native adapter failures and retry on Android/iOS. BUG-004 remains open.

### BUG-004: Profile functionality produces errors / profiles do not work

- **Priority:** P0 Critical
- **Status:** PARTIAL FIX IMPLEMENTED; unlock-to-profile-selection navigation and wrong-password regression coverage added but not executed; profile relaunch, DB reopen and full device verification outstanding
- **Expected:** Create, list, select, switch, lock, reopen and delete/archive (if supported) profiles safely. Each profile has an isolated encrypted database and key lifecycle.
- **Code areas:** `lib/features/profiles/presentation/profiles_screen.dart`, `lib/core/profiles/profile_registry.dart`, encrypted registry store, profile database provisioner, `ProfileDatabaseSessionController`, master credential/key envelope services, `ProfileAccessScope`.
- **Known source observations:** Profile creation spans registry creation, database provisioning, database-handle adoption and optional notification activation. A failure after registry creation could leave a registered profile without a fully provisioned database. Profile selection previously changed the registry's in-memory active ID before the target database had opened. More critically, `switchProfile` previously closed the current database before verifying the supplied master password, so a wrong password could unnecessarily close the working profile.
- **Required investigation:** Obtain exact user-facing error text and identify each failing stage. Test clean install, first profile, second profile, switch, app relaunch, wrong password, failed provisioning and retry. Audit orphan cleanup and recovery without deleting valid data.
- **Fix evidence (2026-12-09, branch `m210-native-fault-injection-foundation`):** `ProfileDatabaseSessionController.switchProfile` now verifies the master credential before closing the current database, then reuses that successful verification for the target open rather than performing PBKDF2 twice. `ProfilesScreen._select` now commits the registry selection only after the target database has opened successfully. Added tests proving a wrong password leaves the current handle/profile active and that the active handle remains open while credential verification is pending, then closes only after verification succeeds. A second partial fix now checks whether a wrapped profile database key remains after failed creation. Only when no wrapped key remains does the UI remove the newly created registry record. If recoverable key material remains, the profile registry entry is preserved. Added registry compensation tests and provisioner key-state tests, including injected database-open failure with successful cleanup and injected cleanup failure that must preserve the wrapped key. Added a two-profile switching regression test that writes separate account, category and transaction rows, switches away and back, then checks each profile sees only its own rows. A further startup fix now sends successful password or biometric unlock to the Profiles page, and new app sessions start at `/profiles` rather than Dashboard. This requires explicit selection and master-password verification to reopen the encrypted database after process restart; it avoids presenting Dashboard as usable while no database session is open.
- **Verification:** The unlock-navigation widget regression test now checks that an incorrect password keeps the lock screen visible and that a subsequent correct password navigates to Profiles. It is source-added only. GitHub Actions run `48312125603` for HEAD `7456d440aa349a6f3b9627eb6b7bd40882cada5c` reported setup/format and Android jobs failed with empty step lists and no runner name; iOS remained queued. This indicates runner/job initialization failure before any workflow step, not a Dart formatter or test diagnostic. Flutter tests/analyzer and Android device tests have not run. No runtime pass is claimed. The compensation only removes the registry entry after the provisioner reports no wrapped key; a retained key causes the registry record to be preserved for recovery. This is a partial lifecycle safety fix, not closure of BUG-004. The retained-material path is now covered by an additional retry regression: after an injected database-open failure and injected cleanup failure preserve both database and wrapped key, clearing the transient failures and opening the same profile with the correct master password must successfully reopen the original profile-owned database. This proves the provisioner-level retry path in the in-memory fault fixture only; it does not prove the UI recovery experience, physical storage durability or SQLCipher device behaviour. A further UI correction fixes an error-visibility bug: failed profile creation previously assigned the error and then called `_load()`, whose successful path cleared the error. The screen now reloads first, then restores the failure message, retains the profile reference only when cleanup could not be confirmed or wrapped key material remains, and displays an explicit retry-open action for that retained profile. The retry uses the existing profile selection/password-verification/open path and does not recreate or overwrite the profile. A Python source-contract regression was added for ordering and retry wiring; it is not a Flutter widget test.
- **Required tests:** Two-profile isolation test with distinct accounts/categories/transactions; reopen each and prove no cross-profile visibility; failure injection at each creation stage; app relaunch and wrong-password tests. A controller-level in-memory isolation regression test is now added; it verifies separation across switches. The real SQLCipher integration test was also expanded to use matching account/category/transaction IDs with different per-profile values, reject cross-profile repository access, then close and reopen both encrypted databases and verify the correct category and transaction values persist. Both tests remain unexecuted pending an Android/iOS integration-test run.
- **Closure:** Full profile lifecycle and isolation tests plus Android device verification.

### BUG-005: Bank account cannot be added

- **Priority:** P1 High
- **Status:** FIX IMPLEMENTED; repository regression tests added but not executed; DEVICE VERIFIED not established
- **Expected:** Add a bank account with name, optional last four digits, currency and opening balance; account is persisted and selectable in transactions.
- **Code areas:** `lib/features/finance/presentation/accounts_screen.dart`, `AccountRepository`, finance schema and active database session.
**Fix evidence (2026-12-09):** `AccountRepository.create` now rejects blank IDs/names and unsupported account types before attempting the SQL insert, trims ID/name before persistence, validates the supported account type set (`bank`, `cash`, `savings`, `credit`, `other`), validates uppercase three-letter currency codes, and validates/normalizes optional last-four digits. Added `test/features/finance/data/account_repository_validation_test.dart` covering valid account types, INR/USD, trimming, blank fields, invalid type/currency and invalid suffix. This prevents malformed input from surfacing as a raw SQLite CHECK/constraint exception, but does not prove the installed Accounts screen succeeds end-to-end. **UI follow-up (2026-12-09):** Audit found both account-creation dialogs exposed an incomplete subset of repository-supported account types. `AccountsScreen` omitted `credit` and `other`; transaction quick-add omitted `credit`. Both forms now expose all five supported values (`bank`, `cash`, `savings`, `credit`, `other`). Commits: `48a455c65dd308478521b967956e392d8e53f9b6`, `3aaf104cbb32eb4ea90fd345143ecf1a4bb18807`. Added a source-contract guard in `test/tooling/test_account_currency_creation_and_balance_display.py`, commit `b06553fbc1ff7281efde93476e97bfa9b0ab9214`. It is not executed; localized labels and end-to-end create/select/reopen remain unverified.
- **Known source observations:** Add Account dialog calls AccountRepository.create with active profile/database. The form validates account name, decimal opening balance and three-letter currency. This is not evidence of a successful insert on-device.
- **Investigation:** Capture exact error; check active DB handle, schema version, type CHECK constraint, account_last4 validation, currency normalization, opening balance conversion, unique constraints and repository SQL.
- **Required tests:** Bank/cash/savings creation; INR and USD; optional/invalid last4; zero and decimal opening balance; duplicate names policy; persistence and transaction selector.
- **Fix evidence:** None.
- **Verification:** Tests are source-added only and have not run. No Flutter widget test, SQLCipher persistence or Pixel 6 Pro flow has run.
- **Closure:** Device creates account, displays it, survives restart and can be used in transaction.

### BUG-006: User reports that most app features do not work (broad app-wide reliability complaint)

- **Priority:** P0 Critical release-blocking umbrella issue
- **Status:** REPORTED; systematic smoke-test inventory required
- **User wording/meaning:** User described the app as having too many issues and said approximately 99% of features are not working.
- **Important qualification:** The 99% figure is the user's assessment, not a measured defect rate. Do not repeat it as an objectively measured statistic.
- **Expected:** Every visible feature has a usable, tested end-to-end workflow or is clearly marked unavailable/unfinished.
- **Required action:** Create a route-by-route and workflow-by-workflow test matrix. Include Dashboard, accounts, categories, transaction entry/history/bin, budgets, reports, ledger/settlements, recurring rules, profiles, backup/restore, TrackWallet CSV/PDF, bank SMS manual import, settings/localization/theme/date format, notifications and Android Quick Entry.
- **Required outcome:** Each feature classified PASS, FAIL, BLOCKED or NOT TESTED with exact evidence. Do not infer feature completion from source files or navigation entries.
- **Fix evidence:** None.
- **Closure:** No P0/P1 defect remains open; every advertised core workflow has an evidence-backed status.

### BUG-007: Core category and bank account setup unavailable together

- **Priority:** P1 High
- **Status:** INVESTIGATING; one transaction-entry failure-visibility defect fixed in source; integrated workflow remains unverified
- **Expected:** After profile unlock, user can create a category and bank account and then create an income/expense transaction using both.
- **Impact:** Even if individual screens work in isolation, inability to connect setup -> transaction makes the app unusable.
- **Required test:** Fresh install -> create master password -> create profile -> verify defaults -> create manual category -> create bank account -> save income and expense -> relaunch -> verify category/account/transaction/balance.
- **Source audit finding (2026-12-09):** TransactionEntryScreen._load() already stored database/profile loading failures in _loadError, but build() never read that field. A failed account/category load therefore fell through to the normal entry form with empty dropdowns, hiding the actual setup error and making the user-facing failure misleading.
- **Fix evidence (2026-12-09):** Transaction entry now renders the captured load error and a Retry action instead of showing an apparently usable empty form. Retry reruns the existing profile-scoped load path. Commit: 906b7a5663718b46d18b7bd4d84b9e7ebcd6162e. Added source-contract regression guard: e31c81df049d6665d191b378918b73895bf89169.
- **Verification:** Neither the Python source-contract guard nor Flutter analyzer/widget tests have been executed on this change. No Android runtime result is claimed. This corrects error visibility only; it does not prove category/account creation or transaction persistence.
- **Closure:** Full integrated workflow passes on Android.

## BUG-004 follow-up: preserve current profile until replacement profile provisions (2026-12-09)
- **Priority:** P0.
- **Finding:** Even after rejecting a wrong password before side effects, profile creation still closed the active database before creating/opening the new profile database. A provisioning failure could leave the user's existing profile unnecessarily closed.
- **Fix implemented:** Create the registry record and provision/open the new profile first. Keep the current profile active while provisioning runs. Only after the new encrypted database handle is successfully returned, close the old session and adopt the new handle. If provisioning fails, the existing active database remains open; the existing compensation/retry path handles the incomplete new profile.
- **Regression guard:** Added a source-order guard asserting provisioner creation precedes `closeAll()`, which precedes handle adoption. Not executed.
- **Important implementation refinement:** The first draft used factory-wide `closeAll()` after provisioning, which would also close the newly opened handle because the SQLCipher factory tracks all profile handles. Replaced it with `closeProfile(previousProfileId)` before adoption, so only the previous profile is closed and the new handle remains registered with the factory. The regression guard rejects factory-wide close in this flow.
- **Status:** FIX IMPLEMENTED, NOT TESTED. Verify actual SQLCipher supports simultaneous profile handles during provisioning, failure compensation, Flutter tests and Android device workflow. BUG-004 remains open.

- **Priority:** P0, profile lifecycle safety.
- **Finding:** `ProfilesScreen._create()` previously called `databaseSession.closeAll()` before `MasterPasswordProfileDatabaseProvisioner.create()` verified the supplied master password. A wrong password could therefore close the currently active profile even though profile creation subsequently failed.
- **Fix implemented:** Explicitly call `scope.credentials.verify(password)` before password-rotation recovery, closing the active database, or creating a registry record. The provisioner retains its own verification as defense in depth.
- **Regression guard:** Added a source-order test asserting credential verification precedes recovery, `closeAll()`, and registry creation. This guard has not been executed.
- **Status:** FIX IMPLEMENTED, NOT TESTED. Flutter widget/runtime verification and wrong-password device reproduction remain open. BUG-004 remains open.

## Additional pre-existing M210 defects and blockers to retain

These are existing project audit items, not necessarily user-reproduced app bugs. Do not merge them into the user-reported items or imply the user observed them.

### BUG-008 follow-up: preserve restore artifacts when SQLCipher verification close fails (2026-12-09)
- **Priority:** P0.
- **Finding:** Restore's staging probe was closed in a `finally`, but the outer cleanup unconditionally deleted the stage file even if native close threw. The final verification connection's close error was caught as a normal replacement failure, which then deleted the target and renamed rollback while the native connection might still be open.
- **Fix implemented:** A failed staging-probe close preserves the stage artifact and aborts before touching the current target. A failed final-verification close preserves both replacement target and rollback artifact and refuses destructive cleanup/rename while connection state is uncertain. The profile mutation gate still releases in the outer `finally`.
- **Regression guards added:** Contract checks cover stage preservation, target+rollback preservation and mutation-gate release. Not executed.
- **Status:** FIX IMPLEMENTED, NOT TESTED. Requires injected native close failures at both probe points and filesystem-level recovery verification. BUG-008 remains open.

### BUG-008 follow-up: discover file-level interrupted restore artifacts after restart (2026-12-09)
- **Priority:** P0.
- **Finding:** The journal scanner inspected `restore_commit_*.json` only. The SQLCipher factory separately refused a new restore when `.restore-stage` or `.restore-rollback` existed, but normal profile open did not check those artifacts. A process interruption after either probe-close failure could therefore leave preserved files that were not listed in recovery review and did not block opening the canonical target.
- **Fix implemented:** Added a read-only SQLCipher database-directory inventory for per-profile stage/rollback files and their WAL/SHM/journal sidecars. Inventory does not follow links or mutate artifacts. Profile database open, create, delete and restore fail closed when matching artifacts exist. Recovery review lists the affected profile and artifact names without offering automatic deletion or rename. Backup restore preflight also blocks while these artifacts need manual review.
- **Regression coverage added:** A Dart filesystem test covers multiple profiles, stage/rollback and sidecar discovery, deterministic ordering, unrelated-file exclusion, matching symlink inventory without following its target, missing roots and non-directory roots. Source-contract checks cover open blocking, recovery review display and backup restore preflight. Neither test suite has been executed in this environment.
- **Additional containment:** If a journal recovery item and file-level stage/rollback artifacts belong to the same profile, the UI disables the previous-generation action. The handler also rescans before proceeding and fails closed if the scan itself errors or artifacts appear before execution. This avoids entering the journal rollback executor, which relies on the normal restore primitive and cannot safely consume unresolved file-level artifacts.
- **Status:** FIX IMPLEMENTED, NOT TESTED. No automatic file-level recovery executor exists yet. BUG-008 remains open until explicit recovery decisions, native fault injection and device validation are complete.

### BUG-008 follow-up: read-only SQLCipher restore layout classifier (2026-12-09)
- **Priority:** P0.
- **Finding:** File inventory alone reports artifact names but cannot distinguish canonical-target/stage/rollback combinations. Recovery review needs a deterministic structural snapshot without treating file existence as proof of database validity.
- **Implemented:** Added a read-only per-profile layout classifier for clean state, target+stage, target+rollback, target+both, missing-target+stage, missing-target+rollback, missing-target+both, sidecars-only, and ambiguous/unrecognized/non-regular entries. It uses no-follow directory enumeration and does not open, authenticate, rename, promote or delete any file.
- **Safety boundary:** The result is structural evidence only. Every candidate still requires correct profile-key authentication, SQLCipher integrity and foreign-key checks, embedded profile-ID verification, successful native connection close, and a separately designed durable installation protocol before any recovery mutation.
- **Regression coverage added:** 13 Dart filesystem tests cover the layout matrix, sidecar reporting, unrecognized entries, symlink classification without following the target, missing roots and invalid roots. Tests are added but have not been executed.
- **Status:** CLASSIFIER IMPLEMENTED, NOT TESTED OR WIRED TO A RECOVERY ACTION. No automatic recovery is enabled. BUG-008 remains open.

## BUG-008: Restore compensation and rollback durability not fully verified
- **Priority:** P0 Critical for destructive restore safety
- **Status:** INVESTIGATING / BLOCKED on current platform verification
- **Details:** Receipt/database mutation flags may not reflect partial mutation if a filesystem operation changes state then throws. Cleanup may remove staged artifacts needed after failed compensation. Journal durability and recovery reconciliation need fault injection. Destructive restore remains fail-closed.
- **Required:** Inject failure at every mutation and cleanup boundary; assert on-disk identities, journal phase and retained recovery artifacts; verify Android and iOS separately.
- **Closure:** All M210 durability gates pass on exact current branch and destructive actions remain disabled until approved.

### BUG-009: iOS staged-file open must not block on a raced FIFO
- **Priority:** P1 High security/reliability hardening
- **Status:** FIX IMPLEMENTED; TESTED/DEVICE VERIFIED not established for latest HEAD
- **Details:** iOS Darwin adapter open flags include `O_RDONLY | O_NOFOLLOW | O_NONBLOCK` before fstat/identity checks, preventing a raced FIFO from blocking at open.
- **Recorded source commit:** `845e40bffdaf5ccb6089b71666481c0eac1f0ee`; subsequent source-contract and master-plan commits led to recorded HEAD `4dff095d68dbeb882cb6ac0a018af80cca18b7b0`.
- **Validation gap:** Latest commit has not been proven by current Swift host test, iOS Simulator build or device race test.
- **Closure:** Current-head host test + Simulator build; physical race test if available.

### BUG-010: New-device restore orchestration incomplete
- **Priority:** P0 Critical before advertising cross-device restore
- **Status:** INVESTIGATING; feature incomplete
- **Details:** Backup contains encrypted DB/key/receipt/registry materials, but restore UI is same-device oriented and depends on an existing local master verifier/profile. No complete atomic coordinator across registry, secure storage, DB key, receipt key, DB and receipts.
- **Closure:** Dedicated new-device restore coordinator, durable journal, full rollback/crash tests and clean-device success/reopen validation. Do not advertise cross-device restore until then.

### BUG-011: Google identity/cloud backup/sync backend not complete
- **Priority:** P1 High before advertising cloud capability
- **Status:** PLANNED / NOT IMPLEMENTED as a complete verified feature
- **Details:** User wants optional Google sign-in, optional encrypted cloud backup/cross-device sync and full offline use without Google. Local Master Password and local profile creation must not depend on Google. Disconnect must not delete local data. A valid OAuth configuration and secure backend are prerequisites; no fake working sync claim.
- **Closure:** End-to-end OAuth, encrypted backup/sync backend, conflict handling, disconnect/offline tests and explicit user authorization.

## Current defect queue

1. BUG-001 password erase/retype (P0)
2. BUG-004 profile lifecycle/errors and isolation (P0)
3. BUG-006 app-wide smoke test inventory (P0)
4. BUG-008 restore durability (P0)
5. BUG-010 new-device restore incomplete (P0 before feature claim)
6. BUG-002 default category seed (P1)
7. BUG-003 manual category creation (P1)
8. BUG-005 bank account creation (P1)
9. BUG-007 integrated category/account/transaction workflow (P1)
10. BUG-009 iOS FIFO nonblocking hardening validation (P1)
11. BUG-011 optional Google/cloud capability incomplete (P1 before feature claim)
12. BUG-019 journal-prefix continuity and file-backed journal-store enforcement (P0 restore safety; source remediation committed, tests not executed)

## Evidence log

| Date | Evidence | Result |
|---|---|---|
| 2026-12-09 | Source inspection of `finance_schema.dart` | Categories table is created; no default seed insertion found in inspected create path. Trace all provisioners/migrations before final conclusion. |
| 2026-12-09 | Source inspection of `categories_screen.dart` | Manual category dialog and repository call exist; runtime success not established. |
| 2026-12-09 | Source inspection of `accounts_screen.dart` | Account dialog and repository call exist; runtime success not established. |
| 2026-12-09 | Source inspection of `profiles_screen.dart` | Profile creation is a multi-stage registry/provisioner/session operation; failure/retry integration tests needed. |
| 2026-12-09 | Source inspection of `app_lock_screen.dart` and `app_session_manager.dart` | App-level unlock is distinct from profile database unlock. User's password text-field issue not reproduced in this inspection. |
| 2026-12-09 | M210 HEAD `9a89d46a224b5dbabc2e7eae78ed4efdb857e156`: existing-install password field and widget regression addition | Added explicit visible-password keyboard type and erase/retype + show/hide widget regression. Test not executed; device verification outstanding. |

## Update rules

- Append new reports; do not overwrite older symptom details.
- Update status only with evidence. Include exact commit SHA, test command/count, build ID and device/platform when available.
- Keep root-cause hypotheses labelled as hypotheses until reproduced.
- A source-code presence check is not a pass.
- A test pass on a stale commit is not evidence for current HEAD.
- Never mark CLOSED without required retest.
 (2026-12-09)
- **Priority:** P0, profile lifecycle safety.
- **Finding:** `ProfilesScreen._create()` previously called `databaseSession.closeAll()` before `MasterPasswordProfileDatabaseProvisioner.create()` verified the supplied master password. A wrong password could therefore close the currently active profile even though profile creation subsequently failed.
- **Fix implemented:** Explicitly call `scope.credentials.verify(password)` before password-rotation recovery, closing the active database, or creating a registry record. The provisioner retains its own verification as defense in depth.
- **Regression guard:** Added a source-order test asserting credential verification precedes recovery, `closeAll()`, and registry creation. This guard has not been executed.
- **Status:** FIX IMPLEMENTED, NOT TESTED. Flutter widget/runtime verification and wrong-password device reproduction remain open. BUG-004 remains open.

## Additional pre-existing M210 defects and blockers to retain

These are existing project audit items, not necessarily user-reproduced app bugs. Do not merge them into the user-reported items or imply the user observed them.

### BUG-008: Restore compensation and rollback durability not fully verified
- **Priority:** P0 Critical for destructive restore safety
- **Status:** INVESTIGATING / BLOCKED on current platform verification
- **Details:** Receipt/database mutation flags may not reflect partial mutation if a filesystem operation changes state then throws. Cleanup may remove staged artifacts needed after failed compensation. Journal durability and recovery reconciliation need fault injection. Destructive restore remains fail-closed.
- **Required:** Inject failure at every mutation and cleanup boundary; assert on-disk identities, journal phase and retained recovery artifacts; verify Android and iOS separately.
- **Closure:** All M210 durability gates pass on exact current branch and destructive actions remain disabled until approved.

### BUG-009: iOS staged-file open must not block on a raced FIFO
- **Priority:** P1 High security/reliability hardening
- **Status:** FIX IMPLEMENTED; TESTED/DEVICE VERIFIED not established for latest HEAD
- **Details:** iOS Darwin adapter open flags include `O_RDONLY | O_NOFOLLOW | O_NONBLOCK` before fstat/identity checks, preventing a raced FIFO from blocking at open.
- **Recorded source commit:** `845e40bffdaf5ccb6089b71666481c0eac1f0ee`; subsequent source-contract and master-plan commits led to recorded HEAD `4dff095d68dbeb882cb6ac0a018af80cca18b7b0`.
- **Validation gap:** Latest commit has not been proven by current Swift host test, iOS Simulator build or device race test.
- **Closure:** Current-head host test + Simulator build; physical race test if available.

### BUG-010: New-device restore orchestration incomplete
- **Priority:** P0 Critical before advertising cross-device restore
- **Status:** INVESTIGATING; feature incomplete
- **Details:** Backup contains encrypted DB/key/receipt/registry materials, but restore UI is same-device oriented and depends on an existing local master verifier/profile. No complete atomic coordinator across registry, secure storage, DB key, receipt key, DB and receipts.
- **Closure:** Dedicated new-device restore coordinator, durable journal, full rollback/crash tests and clean-device success/reopen validation. Do not advertise cross-device restore until then.

### BUG-011: Google identity/cloud backup/sync backend not complete
- **Priority:** P1 High before advertising cloud capability
- **Status:** PLANNED / NOT IMPLEMENTED as a complete verified feature
- **Details:** User wants optional Google sign-in, optional encrypted cloud backup/cross-device sync and full offline use without Google. Local Master Password and local profile creation must not depend on Google. Disconnect must not delete local data. A valid OAuth configuration and secure backend are prerequisites; no fake working sync claim.
- **Closure:** End-to-end OAuth, encrypted backup/sync backend, conflict handling, disconnect/offline tests and explicit user authorization.

## Current defect queue

1. BUG-001 password erase/retype (P0)
2. BUG-004 profile lifecycle/errors and isolation (P0)
3. BUG-006 app-wide smoke test inventory (P0)
4. BUG-008 restore durability (P0)
5. BUG-010 new-device restore incomplete (P0 before feature claim)
6. BUG-002 default category seed (P1)
7. BUG-003 manual category creation (P1)
8. BUG-005 bank account creation (P1)
9. BUG-007 integrated category/account/transaction workflow (P1)
10. BUG-009 iOS FIFO nonblocking hardening validation (P1)
11. BUG-011 optional Google/cloud capability incomplete (P1 before feature claim)

## Evidence log

| Date | Evidence | Result |
|---|---|---|
| 2026-12-09 | Source inspection of `finance_schema.dart` | Categories table is created; no default seed insertion found in inspected create path. Trace all provisioners/migrations before final conclusion. |
| 2026-12-09 | Source inspection of `categories_screen.dart` | Manual category dialog and repository call exist; runtime success not established. |
| 2026-12-09 | Source inspection of `accounts_screen.dart` | Account dialog and repository call exist; runtime success not established. |
| 2026-12-09 | Source inspection of `profiles_screen.dart` | Profile creation is a multi-stage registry/provisioner/session operation; failure/retry integration tests needed. |
| 2026-12-09 | Source inspection of `app_lock_screen.dart` and `app_session_manager.dart` | App-level unlock is distinct from profile database unlock. User's password text-field issue not reproduced in this inspection. |
| 2026-12-09 | M210 HEAD `9a89d46a224b5dbabc2e7eae78ed4efdb857e156`: existing-install password field and widget regression addition | Added explicit visible-password keyboard type and erase/retype + show/hide widget regression. Test not executed; device verification outstanding. |

## Update rules

- Append new reports; do not overwrite older symptom details.
- Update status only with evidence. Include exact commit SHA, test command/count, build ID and device/platform when available.
- Keep root-cause hypotheses labelled as hypotheses until reproduced.
- A source-code presence check is not a pass.
- A test pass on a stale commit is not evidence for current HEAD.
- Never mark CLOSED without required retest.


### BUG-012: Existing profile database schema migration callback missing

- **Priority:** P1 High
- **Status:** FIX IMPLEMENTED; source-contract regression test added but not executed; SQLCipher migration/device verification outstanding.
- **Finding (2026-12-09):** `SqlCipherProfileDatabaseFactory.createEmpty()` wired `onUpgrade` to `FinanceSchema.migrate`, but the normal existing-database path `_openAndRegister()` supplied `version: schemaVersion` without an `onUpgrade` callback. Finance schema is currently version 19 and contains a v18-to-v19 category-seeding migration. The documented `sqflite_sqlcipher` API states that version changes are handled by `onUpgrade`; the missing callback meant this open path did not explicitly apply the application's migration logic.
- **Fix implemented (commit 196bfb7ad51186910f941e4866f08c3a5d183383):** Added the same `FinanceSchema.migrate(database, oldVersion, newVersion)` callback to the existing-profile open path. No schema version or user data was changed by this code edit.
- **Regression guard (commit c102c6483072802441e057cb5bc5edec8b9f2b16):** Added `test/core/database/sqlcipher_profile_database_factory_migration_contract_test.dart` to assert that `_openAndRegister()` passes the schema version and migration callback.
- **Verification boundary:** Neither Flutter test nor a real encrypted v18-to-v19 SQLCipher migration has run. Confirm the migration against an actual encrypted database fixture on Android and iOS, then verify existing transactions, user categories, renamed/archived categories and profile reopen. This defect is not TESTED or CLOSED.
- **References:** `sqflite_sqlcipher` API documentation for `openDatabase` and `OnDatabaseVersionChangeFn`: https://pub.dev/documentation/sqflite_sqlcipher/latest/sqflite/openDatabase.html and https://pub.dev/documentation/sqflite_sqlcipher/latest/sqlite_api/OnDatabaseVersionChangeFn.html


### BUG-013: Dart source syntax corruption blocks hosted verification

- **Priority:** P0 Release blocker
- **Status:** SOURCE REPAIR COMMITTED; fresh Dart formatting, analyzer and Flutter tests pending.
- **Finding (Codemagic build #28, 2026-12-09):** `finance_repositories.dart` contained an unterminated account suffix RegExp and 10,309 lines of repeated repository definitions appended after the first complete set. The repeated tail caused duplicate class declarations and cascading Dart parser errors.
- **Repair:** Commit `5d6da25cc203b11c29ca8aa0513f5036b07d5406` retains the first complete 2,097-line source unit, removes the 10,309-line repeated tail, and restores the exact four-digit suffix expression `RegExp(r'^\\d{4}$')`.
- **Source verification:** One declaration each for AccountRepository, CategoryRepository, BudgetRepository, TransactionRepository and BankSmsImportHistoryRepository; file ends at the first complete BankSmsImportHistoryRepository; malformed duplicate tail absent.
- **Verification boundary:** These are source-structure checks only. Dart format, analyzer, Flutter tests, Android Gradle tests, APK and iOS Simulator builds have not yet been rerun on this repair commit. Codemagic previously reported 15 files needing formatting; resolve formatter output and inspect its diff before accepting it.

### BUG-014: Verification script stopped at the first failed gate and hid later diagnostics

- **Priority:** P0 CI/release process blocker
- **Status:** VERIFICATION AGGREGATOR SOURCE FIX COMMITTED; Codemagic execution pending.
- **User impact:** Repeated build attempts exposed one failure at a time, wasting build attempts and delaying the project. In the 2026-12-10 run, Dart formatting failed and the script exited before Flutter analyzer and the complete Flutter test suite could report their own results.
- **Root cause:** `scripts/verify_flutter.sh` used strict shell failure behavior with sequential format/analyzer/test commands. The first nonzero exit stopped all later independent checks.
- **Fix:** Commits `f5d28ada757c460ead91525d8f7d4e8936bfe319` and `881680f072d18b83675888f258fb246e5cb15440` add a `run_check` aggregator. Native host tests, Dart formatting, full-project Flutter analyzer and complete Flutter tests are each attempted and individually reported. Platform builds are blocked unless every pre-build check passes. The helper handles nonzero commands safely under `set -euo pipefail`.
- **Required regression:** On a controlled branch, introduce one known failure in an early check and confirm all later independent checks still execute, every failure is printed, and platform build steps do not run. Then remove the injected failure and verify the clean path.
- **Verification boundary:** Script source changed, but shell syntax check, controlled failure-injection test and a fresh Codemagic run have not yet been performed. Do not mark TESTED or CLOSED.
- **Permanent lesson:** Never ask the user to repeat a build to discover the next error. Before a build, run broad static/source audits and all independent check suites; aggregate diagnostics; fix all findings; rerun regression tests; only then allow platform builds.

### BUG-015: CI omitted most Python source-contract and tooling regression suites

- **Priority:** P1 Verification coverage gap
- **Status:** SOURCE FIX COMMITTED; execution pending.
- **Finding:** The previous shared verification script ran only `tools/test_native_lock_identity_contract.py`. The repository contains a broader `test/tooling/test_*.py` suite and additional `tools/test_*.py` contracts, including finance, restore, migration, build preflight and full-project audit guards. Those Python suites were not included in the pre-build verification gate.
- **Fix:** Commit `24d5bc678d093b327fd8899e5700286234e26fa0` adds unittest discovery for all Python tooling regression tests and all native/tooling Python contracts. It also switches Flutter analysis to `--fatal-infos`, matching the repository's existing release-gate expectations.
- **Additional CI regression protection:** The failure aggregator now has a dedicated injected-failure test proving a failed check does not suppress later independent checks. Shell syntax validation checks each CI/test shell script individually.
- **Verification boundary:** Source changes only. The new Python suites and the full verification script have not yet run in Codemagic. Any stale or failing contract tests discovered by the first full run must be triaged and fixed, not skipped.

### BUG-016: Full-project audit Python test retained stale schema-v18 expectations

- **Priority:** P1 Test-suite correctness
- **Status:** SOURCE FIX COMMITTED; execution pending.
- **Finding:** `test/tooling/test_milestone_200_full_project_audit.py` asserted that the current `FinanceSchema.version` was 18 and that the current-version no-op migration was 18→18. The production schema is now v19. The v18 threshold widening migration remains a historical migration and must still be tested, but v18 is no longer the current schema.
- **Fix:** Commit `7bfc76a360619f9cb2b570e60cd64903fcf5918a` updates the guard to require schema v19, the v18→v19 default-category seeding migration, and Dart migration coverage for v17→v18, v18→v19, and v19→v19.
- **Verification boundary:** Reviewed the current production migration implementation and Dart migration tests against the updated assertions. Python test execution is still pending because GitHub Actions jobs continue to fail before runner allocation (runner_id 0, no steps). Do not mark TESTED or CLOSED until the complete suite runs.

### BUG-017: Notification schema alignment guard still asserted v18 as current

- **Priority:** P1 Test-suite correctness
- **Status:** SOURCE FIX COMMITTED; execution pending.
- **Finding:** `test/tooling/test_notification_schema_test_alignment.py` still required the Dart migration test to describe v18 as the current schema and matched `static const version = 18`. This contradicted the actual v19 schema and the v18→v19 migration.
- **Fix:** Commit `00c72342bbf7553cf6afa7e5056724e0d8490361` updates the alignment guard to require v19.
- **Verification boundary:** Source inspected and test assertions updated. Python execution remains pending; do not mark TESTED or CLOSED until the complete suite runs.

### BUG-018: Three additional Python schema contracts still expected v18

- **Priority:** P1 Test-suite correctness
- **Status:** SOURCE FIXES COMMITTED; Python execution pending.
- **Finding:** A targeted scan of migration-related Python tests found three more stale current-version assertions: `test_milestone_197_budget_threshold_notifications.py`, `test_milestone_198_configurable_budget_thresholds.py`, and `test_notification_schema_v10_sqlite_migration.py`. Each asserted that schema v18 was current although production is v19.
- **Fixes:** Commits `448cce3f0ef7540d474524d8ad46f7ef1d0685f5`, `b1774c74aea91e11d688e323b49a10e34909148e`, and `68986645fe32065430152e7776578f78cbcc8f39` update current-version assertions and test names to v19. Historical v10, v16 and v17 migration checks remain intact.
- **Verification boundary:** Source assertions reviewed and updated; tests not executed because hosted runners have not started. Keep open until the full Python suite passes.



### BUG-019: Durable compensation journal prefix/transition validation gaps

- **Priority:** P0 Restore safety / data-integrity release blocker
- **Status:** SOURCE FIXES COMMITTED; regression tests authored but NOT EXECUTED. Not TESTED or CLOSED.
- **Finding:** Native and file-backed compensation journal readers/appends did not consistently require the exact initial `prepared` snapshot and every valid adjacent state transition. The file-backed store also allowed non-initial creation snapshots and appends that were not the exact valid successor. These gaps could allow incomplete or impossible journal histories to be accepted.
- **Source remediation already committed on the active M210 branch:** strict initial prepared-state validation; shared `isValidSuccessor` transition checks; enforcement on durable append and native journal reads/reconciliation; native exclusive-create validation; and equivalent create/read/append enforcement in `FileCompensationTransactionJournalStore`.
- **Recorded source commit groups:** `a6e6c1e`, `022bea2`, `2bdf7fd`, `3f7f0f6`, `c0bfabe`, `376da17`, `b476719`, `d341ef1`, `1de4924`, `dac13bc`, `2a9e17e`, `5c1e5a8`, `ec8c877`, `a54a214`, `0bee1ae`, `0ecd9ea`, `7a7ed2f`, `d2255ba`, `2f427c9`, `9c394e0`, `1fd9be7`, `6156986`, `50d1c45`.
- **Regression coverage authored:** missing leading prefix, partial tail, duplicate/skipped/reordered transitions, invalid initial state, impossible mixed forward/rollback histories, manual-review in-flight ordering, error-state consistency, valid forward/rollback sequences, and file-backed create/read/append enforcement.
- **Verification boundary:** None of these latest Dart tests has been executed on the current branch. Flutter format/analyzer, focused and full Flutter tests, native Android/iOS host suites, Codemagic verification and device interruption tests remain outstanding.
- **Next required action:** run the full independent pre-build checks through the approved Codemagic workflow when deliberately authorized and available; fix all failures. Continue M210 native whole-receipts-directory transaction design/implementation and production-adapter fault injection. Keep restore replacement, rollback, unlock and recovery-artifact cleanup disabled.


### BUG-020: Receipts directory interruption model omits canonical destination entry

- **Priority:** P0 Restore safety / crash-recovery classification
- **Status:** DART CONTRACT UPDATED; C++ coordinator core corrected to existing journal protocol; host fault-injection tests authored but NOT EXECUTED; Android JNI/production adapter and iOS adapter not implemented.
- **Finding:** The typed `NativeReceiptsDirectoryTransactionInspection` currently exposes only `originalEntryKind` and `selectedEntryKind`. The actual directory replacement transaction has three distinct entries: canonical destination (C), preserved original generation (O), and selected staged generation (S). A two-entry report cannot explicitly represent all three entry kinds and identities needed to classify every crash point without inference.
- **Dart contract correction committed:** The read-only inspection now carries canonical (C), original-preserved (O), and selected-staged (S) entry evidence; device/inode identities; both parent identities; same-filesystem proof; descriptor-relative/no-follow status; and descriptor revalidation. It classifies initial-ready, original-preserved, selected-installed, unsafe/unknown and unavailable physical states. Only the fully evidenced initial-ready layout is a preflight candidate; the result never authorizes mutation, retry, rollback or deletion.
- **Evidence:** Source review of `restore_compensation_native_receipts_directory_transaction_contract.dart`, its tests, Milestone 38 contract, current Android/iOS bridge and `docs/M210_RECEIPTS_DIRECTORY_TRANSACTION_STATE_MACHINE.md`.
- **Files changed:** Dart contract/test; `android/app/src/main/cpp/restore_receipts_directory_transaction_core.h`; `tools/native_inspector_host_tests/restore_receipts_directory_transaction_core_test.cpp`; `tools/native_inspector_host_tests/run_host_tests.sh`.
- **C++ core boundary:** Added an injected-operations coordinator for lock → verified C/O/S preflight → the exact existing journal intent → C→O and S→C no-replace rename operations → parent sync → identity reinspection → the exact existing journal completion. The two renames are one `installSelectedReceipts` journal operation. It pins both parent device/inode identities across inspections, validates a canonical lowercase UUIDv4 profile binding, rejects O aliasing C, and requires explicit full-tree-safe inspection evidence at preflight and both transition checks. If a journal append fails, it does not append another record and retains the lock; ambiguous rename failures are treated as possible mutation and sent to manual review. The interface is not yet connected to Android JNI and does not perform filesystem operations itself.
- **Android adapter audit:** canonical C derives from `Context.filesDir/private_receipts/<profile UUID>`; selected S is under `Context.noBackupFilesDir/restore_staging`; O is a generated sibling of C. These parents are not assumed to share a filesystem. The existing Kotlin `FileLock` must remain the single lock; JNI must verify a duplicate of its held descriptor rather than acquire a second lock. The existing journal requires one install intent snapshot and one completion snapshot. See `docs/M210_ANDROID_RECEIPTS_DIRECTORY_JNI_ADAPTER_DESIGN.md`.
- **Commits:** Dart contract `32a433e`, C++ core `a802c9d`, journal correction `b467139`, core hardening `6c532ed`, parent identity hardening `1b940bc` / `c5ad15e` / `110e672`, host tests `c3fc8b7` / `ff356aa` / `f872b63` / `7c2e023` / `63777f3` / `7ce734b`, core UUID/tree gates `4d6b53d`, runner `8fadae1`, Android adapter design `c30416d` / `e6a48fe`.
- **Read-only JNI slice (authored, not built):** Added private `nativeInspectReceiptsDirectoryEntries` JNI and unused Kotlin wrapper. It inspects C/O/S entry kinds and identities using no-follow descriptor-relative calls, compares parent devices, and revalidates parent namespace edges and entries. It is not MethodChannel-exposed and cannot mutate. Full recursive tree-safety slot is deliberately false, so it cannot satisfy the coordinator install gate.
- **Verification boundary:** This is a design/source-model correction, not a reproduced data-loss event. Dart and C++ host tests are authored but NOT executed. The new JNI/Kotlin code is authored but NOT compiled or run on Android. No production directory mutation, iOS adapter, Android/iOS build or device test is claimed. Keep all native installation and rollback capabilities disabled.
- **Next:** audit/compile the read-only JNI entry probe and add native host tests for its entry classification and revalidation logic. Then implement recursive no-follow receipt-tree inspection. Only after those gates should the private Android mutation adapter be considered. The existing Kotlin FileLock and durable journal callback integration remain unimplemented. Verify the app's minimum API and fail closed below API 30 or when the symbol/primitive is unavailable. Add production-shared syscall fault injection and execute the host suite before Android compilation. Keep the Flutter MethodChannel installation API unexposed until Android and iOS independently pass.

 
### BUG-021: C/O/S entry classification and identity checks were embedded in JNI

- **Priority:** P0 Restore safety / native inspection correctness
- **Status:** SHARED HELPER EXTRACTED; STANDALONE C++17 HELPER SMOKE CHECK PASSED; COMMITTED REPOSITORY TEST/RUNNER NOT EXECUTED.
- **Finding:** The read-only Android JNI probe contained entry-kind classification and opened-directory identity comparison inline. This made safety predicates difficult to exercise independently of Android/JNI compilation.
- **Fix authored:** Added `restore_receipts_entry_inspection_core.h` with shared POSIX classification for missing, directory, symlink and other entries; stable observation comparison; opened-directory versus no-follow named-entry identity matching; and pinned directory identity matching. Refactored the JNI entry reader to use the shared classifier and opened-directory identity predicate.
- **Regression coverage authored:** entry-kind classification; missing representation; changed inode; changed mode; repeated stable observation; opened descriptor mismatch; named-edge mismatch; and non-directory rejection. Added the focused test to the native host runner.
- **Verification boundary:** A temporary standalone C++17 harness compiled the extracted helper logic with `-Wall -Wextra -Werror`; three focused groups passed. The committed repository test file and complete host runner have not been executed. JNI/Kotlin compilation, Android build, Flutter tests and device validation not performed. This does not implement recursive tree safety. `fullTreeSafe` remains false and all mutation paths remain unavailable.
- **Next:** verify helper/JNI integration with the actual Android NDK/Bionic toolchain, run focused and complete host suites, then implement bounded recursive no-follow receipts-tree inspection with cycle/race handling and host fault injection.

 
### BUG-022: Receipts generation contents were not recursively inspected

- **Priority:** P0 Restore safety / untrusted tree boundary
- **Status:** BOUNDED RECURSIVE INSPECTOR AUTHORED; HOST TESTS AUTHORED, NOT EXECUTED; ANDROID JNI NOT BUILT.
- **Finding:** The previous read-only JNI probe checked only the C/O/S directory entries and identities. A directory could still contain symlinks or special filesystem entries, so its top-level identity alone was insufficient evidence for safe tree handling.
- **Fix authored:** Added a shared JNI-independent descriptor-relative recursive inspector. It uses no-follow opens for child directories and regular files, compares opened and named identities, checks directory snapshots before and after recursion, and fails closed on symlinks/special entries, identity changes, depth overflow or entry-budget overflow. Defaults are depth 32 and observed-entry budget 100,000. Snapshot passes use independent directory stream offsets (`openat(".")`, not `dup()`), and regular-file opens use `O_NONBLOCK` to avoid hanging if an entry is concurrently substituted with a FIFO. Missing generations are allowed as explicit crash-state absence.
- **Integration:** Read-only JNI probe now inspects C, O and S trees and sets the full-tree-safe result slot only when all three inspections succeed. It still cannot mutate and is not exposed through MethodChannel.
- **Regression coverage authored:** clean nested tree, symlink, special file, entry budget exhaustion and missing generation.
- **Verification boundary:** No committed host test execution, complete native runner, Android NDK/JNI build, Gradle test, Flutter test, APK/iOS build or device test. Source review caught and corrected a directory-stream-offset issue before test execution. This inspector checks filesystem structure only, not receipt contents or database integrity. All installation/rollback capabilities remain disabled.
- **Next:** run focused and complete host suites on the approved non-GitHub-Actions build host, then add syscall-level race/fault injection and verify the exact production-shared inspector before any mutation adapter.


### BUG-023: Explicit opened-descriptor directory-type validation

- **Priority:** P0 Restore safety / native inspection correctness
- **Status:** SOURCE HARDENING COMMITTED; REGRESSION TESTS NOT EXECUTED; PLATFORM BUILD NOT VERIFIED.
- **Finding:** The recursive inspector checked that the no-follow named entry was a directory and that its device/inode matched the opened descriptor, but did not independently assert `S_ISDIR` on the opened descriptor's own `fstat` result. The identity match makes a type mismatch unlikely on normal filesystems, but the descriptor type should be an explicit invariant rather than an implication.
- **Fix authored:** Added explicit `S_ISDIR(opened.st_mode)` checks for both the generation root and each recursively opened child directory before accepting the identity comparison.
- **Verification boundary:** Source-only change. No host test, Android NDK/JNI build, Gradle test, Flutter test, APK/iOS build or device test has been run. No mutation capability is enabled.
- **Next:** introduce deterministic syscall-level fault/race injection around the same production-shared tree inspector, cover open/stat/snapshot/close failures and namespace substitution, then execute focused and full host suites on an approved non-Actions host.


### BUG-024: Recursive inspector had no production-shared syscall injection seam

- **Priority:** P0 Restore safety / fault-injection coverage
- **Status:** INJECTION SEAM AND ROOT-LEVEL FAILURE CASES AUTHORED; TESTS NOT EXECUTED; NESTED RACE COVERAGE INCOMPLETE.
- **Finding:** The recursive inspector called POSIX filesystem and directory-stream functions directly, preventing deterministic fault injection against the exact production-shared traversal logic.
- **Fix authored:** Added a narrow `Syscalls` function table to the shared inspector. Production defaults point to POSIX implementations; tests can override open-at, no-follow stat-at, descriptor stat, directory stream open/read/close and descriptor close operations. Routed inspector filesystem operations and cleanup dispatch through this table.
- **Tests authored:** Added deterministic root `openat` denial (EACCES) and initial root `fstatat` failure (EIO) cases. Existing structural cases remain.
- **Important limitation:** This is only the first injection slice. Nested child open/stat failures, directory stream read failures, disappearance/replacement races, between-snapshot changes and cleanup/close fault assertions are not yet covered. Close return values are currently not treated as independent safety failures. The seam does not itself prove race resistance.
- **Verification:** No compiler or test execution was performed. No host runner, Android NDK/JNI, Gradle, Flutter, APK/iOS or device result is claimed. No mutation capability added.
- **Next:** complete deterministic nested-stage fault/race tests, assert descriptor cleanup on all exits, define fail-closed handling for stream/descriptor close errors, then execute focused and complete native host suites on an approved non-GitHub-Actions host.


### BUG-024: Recursive inspector lacked deterministic nested syscall and race injection

- **Priority:** P0 Restore safety / fault-injection coverage
- **Status:** SHARED SYSCALL SEAM AND FAULT/RACE TESTS AUTHORED; NOT COMPILED OR EXECUTED.
- **Finding:** Direct POSIX calls prevented deterministic testing of failures and namespace changes inside the production-shared recursive traversal.
- **Implementation:** Added a `Syscalls` table to the shared inspector for open-at, no-follow stat-at, descriptor stat, directory stream open/read/close and descriptor close. Production defaults use the POSIX functions; host tests override selected operations.
- **New deterministic cases authored:** root open-at denial; root stat-at failure; nested directory open-at denial; nested stat-at failure; nested descriptor fstat failure; directory stream read failure; directory stream close failure; descriptor close failure; regular-file-to-FIFO substitution at open; and nested-directory rename/replacement before final identity revalidation. Existing structural cases remain.
- **Fail-closed hardening:** A nonzero directory-stream close, regular-file descriptor close, child-directory descriptor close or root descriptor close now makes inspection fail. The inspector never accepts a tree after a reported close error.
- **Remaining coverage gaps:** Need explicit entry-disappearance between snapshot and open, symlink substitution race, additions/removals between before/after snapshots, `fdopendir` failure and cleanup verification for every early-return branch. Faults in the initial root stat/open sequence are partially covered, but all syscall positions are not exhaustively enumerated.
- **Verification boundary:** All additions are source/test-authored only. No C++ compiler or host runner has executed. No Android NDK/JNI or Gradle build, Flutter tests/builds, iOS build or device test is claimed. No receipt mutation capability added.
- **Next:** close the remaining race/cleanup gaps, then compile and run the focused test and complete host suite on an approved non-GitHub-Actions host. Do not treat authored assertions as passing tests.


### BUG-024 coverage amendment (2026-12-10)

- Extended the shared inspector test seam coverage with entry disappearance between snapshot and open; directory-to-symlink substitution before open; insertion between the before/after directory snapshots; and removal between the snapshots.
- Corrected the race fixtures so displaced directories are explicitly cleaned up with descriptor-relative unlink/rmdir operations.
- Added the nested descriptor-stat callback used by the injected `fstat` failure case.
- **Verification remains source-only:** these tests have not been compiled or run. The complete native host runner, Android NDK/JNI, Gradle, Flutter, iOS and device verification remain outstanding. The exact race assertions and cleanup behavior still require execution and possible correction.


## BUG-025. Recursive receipt inspector: fdopendir failure cleanup coverage

- **Status:** FIX IMPLEMENTED; regression test authored, not executed.
- Added deterministic injection for `fdopendir()` failure with `EMFILE` in the production-shared recursive tree inspector host test.
- The test verifies inspection fails closed with the original `EMFILE` and that both the failed stream's owned descriptor and the root descriptor are closed through the injected close function.
- Strengthened the before/after root snapshot race fixture to identify the root by both device and inode rather than inode alone.
- **Verification boundary:** source/test authored only. The focused C++17 test and complete native host runner have not been compiled or executed. No Android NDK/JNI, Gradle, Flutter, iOS or device test is claimed. No GitHub Actions used; no restore/mutation capability exposed.
- **Next:** inspect the remaining early-return cleanup paths and errno preservation, then obtain an approved non-GitHub-Actions C++17 host to run the focused test and full native host suite.


## BUG-026. Preserve primary inspector error when fdopendir cleanup also fails

- **Status:** FIX IMPLEMENTED; regression test authored, not executed.
- Extended BUG-025's fdopendir fault case: after injected `fdopendir()` failure (`EMFILE`), injected descriptor-close failures are also returned while the close callback still releases the descriptor.
- The regression assertion requires the inspector to retain the original `EMFILE` as the primary failure and verifies both owned descriptors receive cleanup attempts.
- This checks error precedence and cleanup dispatch for this specific early-return branch; it does not prove every early-return path is leak-free.
- **Verification boundary:** no C++ compilation or test execution. No Android NDK/JNI, Gradle, Flutter, iOS or device validation. GitHub Actions remain unused; restore mutation remains disabled.
- **Next:** continue auditing all cleanup branches and errno handling, then execute focused and complete native host suites on an approved non-Actions C++17 host.


## BUG-027. Preserve primary entry-budget error when directory-stream cleanup fails

- **Status:** FIX IMPLEMENTED; regression test authored, not executed.
- Added a deterministic early-return case where the recursive inspector reaches its configured entry budget and `closedir()` also reports EIO.
- The test requires the original `E2BIG` budget failure to remain primary and verifies the directory-stream close callback was invoked.
- This supplements BUG-026's fdopendir cleanup-error precedence case and covers a separate `ReadDirectorySnapshot` early-return branch.
- **Verification boundary:** no C++ compile/test execution. No Android NDK/JNI, Gradle, Flutter, iOS or device validation. GitHub Actions unused; restore mutation remains disabled.
- **Next:** continue auditing remaining early-return cleanup paths and then run focused and complete native host tests on an approved non-Actions C++17 host.


## BUG-028. Assert directory-stream cleanup on read and entry-budget failures

- **Status:** FIX IMPLEMENTED; regression assertions authored, not executed.
- Strengthened the injected `readdir()` EIO case to assert exactly one matching `closedir()` attempt occurs before the snapshot returns failure.
- Strengthened the entry-budget early-return case to assert exactly one directory-stream close attempt, while retaining the primary `E2BIG` result even when the injected close reports EIO.
- These assertions verify cleanup dispatch for the exercised branches; they do not prove all descriptors are closed on every possible early return.
- **Verification boundary:** no C++ compile or test execution. No Android NDK/JNI, Gradle, Flutter, iOS or device validation. GitHub Actions unused; restore mutation remains disabled.
- **Next:** add cleanup assertions for remaining snapshot/stat/open failure branches and review errno propagation, then execute focused and complete native host suites on an approved non-Actions C++17 host.


## BUG-029. Assert descriptor cleanup on nested open/stat failures

- **Status:** FIX IMPLEMENTED; regression assertions authored, not executed.
- Added explicit descriptor-close assertions to the existing injected root-open, nested-open, nested-`fstatat`, and nested-`fstat` failure cases.
- Expected close counts: root `openat` failure 0; nested `openat` failure 1 (root only); nested `fstatat` failure 2 (opened child plus root); nested descriptor `fstat` failure 2 (opened child plus root).
- These assertions target the identified branches and do not establish exhaustive cleanup correctness.
- **Verification boundary:** no C++ compile/test execution. No Android NDK/JNI, Gradle, Flutter, iOS or device validation. GitHub Actions unused; restore mutation remains disabled.
- **Next:** continue auditing cleanup paths, particularly failed second snapshot and final named-entry revalidation, then execute focused and complete native host suites on an approved non-Actions C++17 host.


## BUG-030. Second-snapshot and final-root revalidation cleanup coverage

- **Status:** FIX IMPLEMENTED; regression tests authored, not executed.
- Added a deterministic `fstatat()` EIO on the second snapshot's `receipt.db` observation. The test asserts the snapshot stream is closed once and the root directory descriptor is closed once.
- Added a deterministic EIO during final root-name identity revalidation. The inspector must fail closed with its existing `ESTALE` result and close the root descriptor once.
- These cases cover two previously untested cleanup exits; they do not establish exhaustive cleanup correctness or test runtime behavior until executed.
- **Verification boundary:** no C++ compilation or test execution. No Android NDK/JNI, Gradle, Flutter, iOS or device validation. GitHub Actions unused; restore mutation remains disabled.
- **Next:** review errno and cleanup precedence across all inspector exits, then run focused and complete native host tests on an approved non-Actions C++17 host.


## BUG-031. Preserve primary snapshot errors when stream cleanup also fails

- **Status:** FIX IMPLEMENTED; regression tests authored, not executed.
- Added a combined `readdir()` EIO plus `closedir()` EIO case. It asserts the read failure remains primary and exactly one stream-close attempt occurs.
- Added a combined second-snapshot `fstatat()` EIO plus `closedir()` EIO case. It asserts the stat failure remains primary and both the stream and root descriptors receive cleanup attempts.
- These cases exercise error precedence and cleanup dispatch on two snapshot unwind paths; they do not prove every cleanup branch or runtime behavior until compiled and executed.
- **Verification boundary:** no C++ compilation or test execution. No Android NDK/JNI, Gradle, Flutter, iOS or device validation. GitHub Actions unused; restore mutation remains disabled.
- **Next:** complete source audit of errno/cleanup behavior and obtain an approved non-Actions C++17 host for focused and complete native test execution.


## BUG-032. Distinguish primary inspector errors from cleanup errors

- **Status:** FIX IMPLEMENTED; regression assertions authored, not executed.
- Updated the injected directory-stream close failure to return independently selectable errno values.
- The combined `readdir()` failure now returns primary `EIO` while `closedir()` reports `EBUSY`; the combined second-snapshot `fstatat()` failure retains `EIO` while `closedir()` reports `ENOSPC`.
- The entry-budget path retains `E2BIG` while stream cleanup reports `EBUSY`.
- This removes the prior ambiguity where primary and cleanup failures both used `EIO`; assertions now distinguish which error won.
- **Verification boundary:** source/test/docs only. No C++ compile or test execution. No Android NDK/JNI, Gradle, Flutter, iOS or device validation. GitHub Actions unused; restore mutation remains disabled.
- **Next:** complete source audit, then run focused and full native host tests on an approved non-Actions C++17 host.


## BUG-033. Preserve stat failure errno across descriptor cleanup

- **Status:** FIX IMPLEMENTED; regression assertion authored, not executed.
- Source audit found that a failed nested-directory `fstat()`/`fstatat()` path read `errno` after calling the descriptor-close callback. A failing close could therefore replace the primary inspection error.
- Updated nested-directory and root preflight stat-failure paths to snapshot the primary errno before cleanup and report it after the close attempt.
- Added a fault-injection case where nested `fstat()` reports `EIO` and descriptor cleanup reports the distinct `EBUSY`; it asserts `EIO` remains primary and both owned descriptors receive close attempts.
- **Verification boundary:** source/test/docs only. No C++ compile or test execution. No Android NDK/JNI, Gradle, Flutter, iOS or device validation. GitHub Actions unused; restore mutation remains disabled.
- **Next:** continue errno/cleanup source audit, then run focused and full native host tests on an approved non-Actions C++17 host.


## BUG-034. Preserve primary inspection errors through final revalidation and root close

- **Status:** FIX IMPLEMENTED; regression assertions authored, not executed.
- Source audit found root cleanup could overwrite an earlier recursive inspection failure. It also collapsed final named-entry `fstatat()` I/O errors into `ESTALE` instead of retaining the syscall errno.
- Updated root finalization to retain an earlier tree-inspection error, otherwise report the final revalidation errno or identity mismatch, and only then report a root-close failure.
- Applied the same explicit errno capture to nested-directory final named-entry revalidation, preserving an actual stat error and preferring it over a later close error.
- Added a regression case for tree `readdir()` EIO plus root descriptor-close EBUSY. Updated final-root injected `fstatat()` failure to expect its actual EIO result.
- **Verification boundary:** source/test/docs only. No C++ compile or test execution. No Android NDK/JNI, Gradle, Flutter, iOS or device validation. GitHub Actions unused; restore mutation remains disabled.
- **Next:** continue auditing cleanup and error precedence, then run focused and full native host tests on an approved non-Actions C++17 host.


## BUG-035. Build #30 verification failures and source-level follow-up

- **Priority:** P0 M210 verification gate.
- **Status:** FOUR TARGETED SOURCE FIXES COMMITTED AFTER BUILD #30; NOT RETESTED. REMAINING PYTHON FAILURES OPEN.
- **Evidence:** User-provided Codemagic screenshot identifies build index #30, ID `6b1ae6d6dbc5e115447847fa`, branch `m210-native-fault-injection-foundation`, commit `08afd31`, status failed. Its downloaded log shows the recursive receipt-tree host test aborted at `g_directory_close_calls == 1` (test line 201). The read-failure test supplied a `readdir` override but did not supply the injected `closedir` callback, so the expected injected close count could not be observed.
- **Committed follow-up:** Added `read_failure.dir_close = InjectDirectoryClose` (commit `2594bdb381a91c4832ee0230afb278bc1788a18e`). Added the required `onUnlocked: () {}` callback to the first-launch widget test (commit `2a65e09bc284a85f724a0669027c0419df14ac8b`) and widget smoke test (commit `746579c2ca2c6d0ed2b2cfbfb821e2888e29a858`). Also removed the duplicated appended tail from `sqlcipher_profile_database_factory.dart` (commit `b3a61a5b33b4d1cf37ed079ed4a3b5b9e40d988b`); the resulting file retains the first complete factory implementation and removes the duplicate malformed continuation.
- **Other Build #30 evidence:** Python tooling suite reported 1,086 tests, 71 failures and 14 errors. The log also reported Dart format changed 27 files, Flutter analyzer reported 1,003 issues including fatal errors, and Flutter tests reported 29 failures. These are Build #30 results for commit `08afd31`, not results for the current branch head. No blanket test-fix or pass is claimed.
- **Verification boundary:** All four follow-up commits are source-reviewed only. No C++ test, Python suite, Dart formatter/analyzer/widget test, Android Gradle/APK, iOS build or device test has been rerun on the current head. GitHub Actions were not used. No new Codemagic build has been started by this work.
- **Next:** Re-run the focused recursive inspector host test and the full native host runner on the current head using an approved non-Actions environment. Then triage Python errors/failures by confirming each current source contract before changing tests or production code. Do not weaken assertions or treat source presence as verification.


## BUG-034. Flutter CI release-gate version-pin contract mismatch

- **Priority:** P0 verification blocker.
- **Status:** FIX IMPLEMENTED; source re-read from GitHub; not executed.
- **Finding:** `.flutter-version` was the declared project pin (3.38.5), but the three Flutter CI jobs hard-coded the same version. The Python release-gate test required `flutter-version-file: .flutter-version` while expecting only two jobs, although the workflow has three (format, Android, iOS). The test and workflow therefore disagreed and the source-contract suite would fail if executed on this head.
- **Fix:** Changed all three jobs to `flutter-version-file: .flutter-version` and changed the regression assertion to require exactly three occurrences.
- **Commits:** `139672544f6405af572567fba8adbb73e5c3de11` (workflow); `1aad9fe5ed92d46c054631c21780e8acd7402433` (test).
- **Verification boundary:** GitHub source re-fetch confirms three pins and the matching assertion. No test execution, Codemagic result, APK or device verification is available for this commit.
- **Next:** obtain and inspect the Codemagic log for this exact HEAD. Continue the existing P0/P1 release blockers; do not weaken the test or mark this defect TESTED until execution passes.


## BUG-035. Android APK build coupled to combined Android+iOS workflow

- **Priority:** P0 delivery/verification blocker.
- **Status:** ANDROID-ONLY WORKFLOW ADDED; not executed.
- **Finding:** The existing Codemagic cloud workflow runs `scripts/verify_flutter.sh --all`, coupling Android APK delivery to iOS Simulator success. This makes it harder to isolate the requested Android build outcome.
- **Change:** Added Codemagic workflow `my-money-manager-android-apk`, which runs the full Android verification gate and publishes only the debug APK artifact. It still runs Python/native/Dart checks and Android Gradle/JUnit before APK packaging; it does not bypass failing tests.
- **Commit:** `cba4f58d4b82c42fab8374b2500a4449b20a9c99`.
- **Verification:** Codemagic YAML re-read from GitHub; workflow block inspected. No build, test or APK has run on this commit. GitHub Actions remain prohibited.
- **Next:** trigger this named workflow in Codemagic for the exact M210 branch HEAD, provide the build log/result, fix the first confirmed root cause and repeat. Do not call this build successful until the artifact exists and passes integrity checks.


### BUG-035 correction / superseding decision (2026-12-11)

The user rejected Android-only verification and explicitly requires Android and iOS to be built and tested together. The temporary Android-only workflow added in commit `cba4f58d` has been removed in commit `f0767412f814c9d7ceb39983482042491e7ac37c`. Do not trigger or recommend it. Use the existing combined `my-money-manager-cloud-build` workflow, which runs `scripts/verify_flutter.sh --all` and publishes both the Android debug APK and iOS Simulator app. BUG-035 is superseded by this correction; it is not evidence of a successful build. Both platform artifacts and all checks remain unverified.


## BUG-036. Native host runner stops after the first failing suite

- **Priority:** P1 verification reliability.
- **Status:** FIX IMPLEMENTED; deterministic regression harness added; not executed on the repository checkout or Codemagic.
- **Finding:** `tools/native_inspector_host_tests/run_host_tests.sh` used `set -e` with sequential compile/run commands. A compile or runtime failure in an early native suite terminated the runner, preventing later independent suites from reporting their own results. This reduced diagnostic coverage and made a single failure hide other native defects.
- **Fix:** Reworked the runner to attempt compile and execution for all six independent native binaries, record each compile/runtime result, clean temporary binaries on exit, and return failure after all eligible suites have been attempted if any failure occurred. A failed compile skips only that binary's execution, not the remaining suites.
- **Regression coverage:** Added `tools/ci_tests/test_native_host_runner_aggregates_failures.sh`. It injects one compiler failure and one executable test failure, asserts all six compile attempts occur, all five successfully compiled binaries are attempted, both failures are reported, and the overall runner exits nonzero. Added this harness to `scripts/verify_flutter.sh` pre-build checks and shell syntax validation.
- **Commits:** runner `60d9c89b789d70289201460073ed14adb6b88fce`; regression harness `01c4edf3a9abc46d19dfd38ef2552ffe2cd97666`; full gate integration `c53a8b7926109548ff6b782beb076c560332ed57`.
- **Verification boundary:** source files and wiring were committed. The new regression harness, native C++ compilation, six native suites, Python suite, Dart/Flutter checks, Android Gradle/APK, iOS/Xcode build and device checks have not been executed on this head. GitHub Actions remain prohibited; the Android+iOS combined Codemagic workflow remains the only hosted full-build path.
- **Closure:** execute the new deterministic harness, then the full native runner and combined platform verification. Do not mark TESTED or CLOSED based on source inspection alone.


## BUG-037. Profile security shortcuts use unregistered Navigator named routes

- **Priority:** P1 High (profile/security navigation)
- **Status:** FIX IMPLEMENTED; source re-read pending; runtime/widget verification not executed.
- **Finding:** `ProfilesScreen` is hosted inside `MaterialApp.router` with GoRouter routes. Its three security shortcuts used `Navigator.of(context).pushNamed('/security/master')`, `'/security/recovery'` and `'/security/migration'`. The app router declares these as GoRouter paths; it does not register matching Navigator named routes. Tapping these shortcuts could therefore fail with an unknown-route error instead of opening the intended screen.
- **Fix:** Replaced all three calls with `context.push(...)`, using the already imported `go_router` package and the exact paths registered in `lib/app/router/app_router.dart`.
- **Commit:** `526640ca6f9568a2b9bb3ccc186e21e612828df6`.
- **Verification boundary:** source change committed. No Flutter analyzer, widget test, Android build, iOS build or device interaction was executed. Do not mark TESTED or DEVICE VERIFIED until the shortcuts are exercised on both platforms.
- **Closure:** Add/execute navigation coverage for all three shortcuts and verify back navigation preserves the Profiles screen state.


## BUG-038. Profile provisioning rollback did not close a returned handle after ownership mismatch

- **Priority:** P0 Critical (encrypted profile lifecycle and rollback safety)
- **Status:** FIX IMPLEMENTED; two deterministic regression cases added; execution not yet verified.
- **Finding:** `MasterPasswordProfileDatabaseProvisioner.create()` awaited the database factory's `open()` and then validated that the returned handle belonged to the requested profile. If `open()` returned a handle tagged with a different profile, `assertProfileOwnership()` threw and the catch block immediately attempted database deletion without first closing the already-open native handle. This could cause deletion to fail on a locked database, or risk deleting backing storage while a native handle remained open.
- **Fix:** Retain the returned handle until ownership validation succeeds. On validation failure, close the handle before database deletion. If handle close fails, stop compensation and preserve the database and wrapped key so the profile remains recoverable rather than deleting material while the handle may still be live.
- **Regression coverage:** Added one test asserting a mismatched-owner handle is closed before database/envelope cleanup; added a second injected-close-failure test asserting the database and wrapped key are preserved and the transient key buffer is cleared.
- **Commits:** production fix `5c5619eeca42c4046d67027ef2ec381784ec6083`; primary regression `9d88d4b18b3ae29b7713e6dcc60ec281ec4e56c9`; close-failure regression `40f7dabc3f4dbb8f62e5b18a2130d40fac7d0370`.
- **Verification boundary:** source committed and re-read. Neither targeted Flutter test nor any full test/build/device verification has been executed. Do not mark TESTED, DEVICE VERIFIED or CLOSED until both new tests and the existing provisioner suite pass.
- **Closure:** execute the complete provisioner test file and relevant profile lifecycle tests, then verify Android and iOS through the single combined build gate.


### BUG-038 additional finding: envelope failure could trigger deletion before this attempt created a database

- During the same provisioning rollback audit, a second destructive edge case was found: the catch block called `databaseFactory.delete(profileId)` even when `wrapDatabaseKey()` failed before `createEmpty()` was attempted. A stale/orphaned database already present under that profile ID could therefore be deleted by a provisioning attempt that had not created it.
- Added `databaseCreationStarted`, set immediately before `createEmpty()` so partial creation followed by an exception is still compensated, while earlier credential/KDF/envelope failures never invoke database deletion.
- Added a regression case that injects envelope-store write failure with a pre-existing database sentinel and asserts zero delete calls, unchanged database bytes and no falsely persisted envelope.
- Additional commits: production correction `4e6a83ee4e33eced1209274907e0b01bc7517b9f`; regression `214e9f10acf1ed2fcc5a55426171d20354addb7c`; assertion-scope correction `945e45fd6c62685d18c96ec60affa1c869c5763e`.
- **Verification boundary:** source re-read only. All three BUG-038 regression cases remain unexecuted.


## BUG-039. Newly provisioned profile handle could become unowned when closing the previous profile failed

- **Priority:** P0 Critical (encrypted profile lifecycle and native handle ownership).
- **Status:** FIX IMPLEMENTED; regression test authored; execution not yet verified.
- **Finding:** During profile creation, the provisioner opened the new encrypted database and returned its native handle. ProfilesScreen then attempted to close the previously active profile before calling adoptCreatedHandle(). If the previous profile's native close failed, control entered the creation catch path while the newly opened handle was still live but had not been registered with ProfileDatabaseSessionController. The retry UI could not reliably manage or close that orphaned handle.
- **Fix:** Added replaceActiveWithCreatedHandle(). It registers the newly provisioned handle with the session controller before closing the previous profile. If previous-profile close fails, both handles remain registered and can be safely drained by a later closeAll() or profile-switch retry. Updated profile creation to use this operation.
- **Commits:** controller 668414632a7748ce0e1dd1d984d25094f3d9f189; Profiles screen ea0636bdd5c735cb6ad83ccd6dbe49669bf0b697; regression test 52f58521a71a5df42c9ac5f00bf7622737a9c01a.
- **Regression coverage:** injects a close failure on the previous profile and asserts both old and newly provisioned handles remain registered, then verifies a subsequent closeAll() closes both and clears session state.
- **Additional regression coverage:** verifies the success path closes the previous profile, activates the new handle, exposes only the new profile as open, and allows a clean closeAll().
- **Additional test commit:** `4982383b18dd7e096ef67ad3bbd458e7a596ea7c`.
- **Verification boundary:** GitHub source commits only. The new test, complete profile-session controller test file, Dart analyzer, Flutter tests, Android build, iOS build and physical-device checks have not been executed. Do not mark TESTED or DEVICE VERIFIED.
- **Closure:** execute the focused controller regression and full session-controller suite; then verify first-profile and multi-profile create/switch/reopen behavior on Android and iOS through the combined build gate.


## BUG-040. Profile replacement could reactivate a handle after a concurrent app lock

- **Priority:** P0 Critical (encrypted profile session lifecycle).
- **Status:** FIX IMPLEMENTED; deterministic race regression added; execution not yet verified.
- **Finding:** `replaceActiveWithCreatedHandle()` awaits closure of the previously active native database. If `closeAll()` begins during that await, the lock operation waits for the profile-specific close and then closes every registered handle. Without a lifecycle-generation check, the suspended replacement could resume after the lock and assign the now-closed newly created handle back to `_activeProfileId`. This would leave the controller reporting an active profile with a closed database after lock completion.
- **Fix:** Capture the session lifecycle generation before replacement. After the previous-handle close completes, reject replacement if the session is closing or the generation changed. This prevents a stale replacement continuation from reactivating a handle after lock.
- **Regression coverage:** Added a deterministic blocking-close test. It pauses old-handle close, starts `closeAll()`, releases the close, and asserts both handles are closed, the replacement future is rejected, and no active/open profile remains.
- **Commits:** controller fix `2223f6c124af11ee36dcf56a9ead33586e8c8ef4`; regression test `bea676a99c2ecbda9d3686e9c61648d62d68e23a`.
- **Verification boundary:** GitHub source updates only. The new race test and complete profile session-controller test file have not been executed; Dart formatting/analyzer, Flutter tests, Android build, iOS build and physical-device verification are not claimed.
- **Closure:** Run the focused race regression and complete session-controller suite on pinned Flutter 3.38.5, then continue the first-profile/create/retry/reopen lifecycle matrix and combined Android+iOS verification.


## BUG-041. Concurrent profile registry mutations could lose profile records

- **Priority:** P0 Critical (profile metadata integrity).
- **Status:** FIX IMPLEMENTED; deterministic regression added; execution not yet verified.
- **Finding:** `ProfileRegistry.create()` performed an uncoordinated read-modify-write. Two concurrent create requests could both read the same old profile list, then each write a different expanded snapshot. The last write would silently discard the other newly created profile. The same lost-update window applied to rename, archive and failed-provisioning compensation because they also read and replace the complete registry snapshot. The encrypted file store serialized physical writes, but that did not serialize the preceding reads and therefore did not prevent stale-snapshot overwrites.
- **Fix:** Added a registry-level mutation queue. Create, select, rename, archive and failed-provisioning compensation now execute sequentially; listProfiles waits for queued mutations before reading. This preserves the complete read-modify-write transaction, not merely the final encrypted file write.
- **Regression coverage:** Added a deterministic test store that pauses the first registry read, starts a second profile creation concurrently, then releases the first. The test asserts both profiles remain present after both futures complete. This test would expose the stale-read/last-write-wins defect without the mutation queue.
- **Commits:** registry fix `6676799debcca34cc8d02bfc5c2e0d23d92506d8`; regression `c6c45036a2fd7b76e3cfd3410ec29090bf79965e`; formatting follow-up `7fb2306c7215f86d4f339f7c9b1a000498ac8464`.
- **Verification boundary:** source re-read only. The new concurrency test and complete registry tests have not been executed. Dart format/analyzer, Flutter tests and Android/iOS builds are not claimed.
- **Closure:** Run the new concurrent-create regression and full registry/encrypted-store tests on pinned Flutter 3.38.5. Continue the M210 P0 lifecycle and restore-durability gates; do not start M211.


## BUG-042. New-device profile restore can leave registry key installed without its profile snapshot

- **Priority:** P0 Critical (cross-device restore atomicity and recovery availability).
- **Status:** RESUMABLE FIX IMPLEMENTED; REGRESSION TESTS ADDED; EXECUTION NOT YET VERIFIED.
- **Finding:** `ProfileRegistrySnapshotInstallationService.installOnNewDevice()` performs read-only preflight, then calls `RegistryRecoveryManager.installAndRecoverOnNewDevice()` to persist the recovery envelope and registry encryption key, and only afterward calls `EncryptedFileProfileRegistryStore.importEncryptedSnapshot()`. If snapshot import fails after the key has been persisted (for example, a filesystem write/rename failure or a concurrent registry-file creation), the method exits with the key and recovery envelope still installed but without the requested profile registry snapshot. A retry through the same service calls `verifyOnNewDevice()`, whose empty-target preflight rejects the already-present key/envelope. The current flow therefore has no demonstrated automatic rollback or resume path for this partial-commit state.
- **Affected code:** `lib/core/profiles/profile_registry_snapshot_installation_service.dart`; `lib/core/security/registry_recovery_manager.dart`; `lib/core/profiles/encrypted_file_profile_registry_store.dart`; `lib/core/security/flutter_secure_registry_key_provider.dart`.
- **Fix:** Added an idempotent recovery-resume path. It authenticates the incoming envelope before changing state, permits an already-present recovery envelope or secure registry key only when it matches the incoming authenticated material, and persists only missing pieces. It does not delete or overwrite existing mismatched key/envelope material. The profile installer now accepts a partial key/envelope state, verifies the encrypted snapshot against the recovered key, and resumes the snapshot promotion. If a registry already exists, retry succeeds only when its encrypted bytes exactly match the requested snapshot and it decrypts to the expected single profile. Repeated installation of the same completed snapshot is idempotent. Existing-registry verification uses the non-key-creating verification path.
- **Regression coverage:** Added tests for interruption after recovery-envelope persistence but before key persistence; simulated interruption after secure key persistence; simulated snapshot-promotion failure after key installation; and repeated exact-snapshot installation. Retry tests reconstruct the recovery manager, registry store and installer to model a fresh app process after interruption. Existing wrong-key, occupied-target and profile-mismatch tests remain in place.
- **Commits:** recovery resume `f026a107d49d76c63b4ba0020ffe693c9b915800`; exact snapshot identity `4c41f5947facc42b177a93c855987da7f5c0f3a5`; installer state machine `830c78c26d723e5e8b27769a035a657764ebb001`; mutable key cleanup `948e505e061c870749add320df00057138fdb36d`; regression tests `138214e3b9fda14873427c76a029a2cb218f4d49`; process-restart retry tests `06df8026692620a8c11a678f18cb38135bacb8bc` and `889703d50dfdab25bace4d0b8b8798a13f723b11`; existing-snapshot verification correction `91e49816dcbe856fd3b7ba47444c9a7dbedcb42c`.
- **Verification boundary:** source re-read only. The new and existing tests have not been executed. No Dart formatting/analyzer, Flutter tests, Android build, iOS build or device verification is claimed. Power-loss durability and cross-process concurrent installers still require hosted/device fault-injection evidence.
- **Closure:** execute the focused restore installation suite and recovery-manager suite on pinned Flutter 3.38.5; add/execute concurrency and process-restart fault tests; then include in the combined Android+iOS hosted verification. Keep PR #1 open, draft and unmerged; do not start M211.

### BUG-042 concurrency follow-up (2026-12-11)

- Added an OS-level exclusive advisory lock on a retained registry.install.lock file in the registry support directory. The complete verify/resume/install sequence now executes while holding this lock, so independent app processes targeting the same app-support directory cannot interleave the restore state machine. The operating system releases the lock when a process exits.
- Added a regression test that starts two independent installer instances concurrently against the same destination and asserts one exact profile snapshot is installed.
- Commits: registry lock bc03c8431bbcf19aef3fe301aab121409c958789; installer lock integration 580eb7a18ed7ee9574a3953310cddf772c3f8675; concurrent installer test f2e6bbd6f5f269d13b3cc588e82b47961d75d8e4.
- Verification boundary: implementation and test are committed but not executed. The concurrent test uses two installer instances in one test process; actual two-process contention, OS lock behavior on Android/iOS, process termination while holding the lock, and power-loss durability remain unverified. The lock serializes restore installers only; it does not yet coordinate unrelated registry writers or recovery-envelope/key mutations initiated outside this installer.
- Next: run the focused suite on Flutter 3.38.5, add a true subprocess contention/termination test where supported, and validate both Android and iOS in the same combined Codemagic run. Do not mark BUG-042 verified or closed.
- Added a further regression that injects an exception inside the guarded operation and verifies a second store instance can acquire the lock afterward, covering the unlock/close `finally` path. Commit: 2553b1d14c6310ceee611a3ca86e6b40ef2d9b3e. This test is authored but not executed.

## BUG-043. Cross-device restore preflight is not transaction-locked with later commit

- Priority: P0 Critical (restore integrity and race prevention).
- Status: AUDIT FINDING; no source fix yet.
- Finding: `CrossDeviceProfileRestorePreflightService.verify()` performs read-only checks for the registry snapshot, database-key envelope and receipt-key envelope. Its own class documentation explicitly states that this is not the commit transaction and that callers must serialize preflight with later installation. The new `registry.install.lock` is acquired only inside `ProfileRegistrySnapshotInstallationService.installOnNewDevice()`. It is not held across preflight and the later database/receipt-key/file restore commit. Therefore the current lock does not establish the documented end-to-end preflight-to-commit serialization boundary. A competing operation could change destination state after preflight and before the separate commit phase unless the caller supplies another shared lock.
- Evidence: source audit of `lib/core/profiles/cross_device_profile_restore_preflight_service.dart`, `lib/core/profiles/profile_registry_snapshot_installation_service.dart`, `lib/core/backup/profile_restore_execution_coordinator.dart`, and `docs/CROSS_DEVICE_PROFILE_RESTORE_PREFLIGHT_ORCHESTRATION_MILESTONE.md`.
- Required correction: identify the actual cross-device restore entry point and introduce one shared transaction coordinator/lock whose lifetime spans read-only preflight, all registry/database/receipt key persistence, file promotion, verification, and rollback. Every competing writer for those same resources must cooperate with the same lock. Do not simply hold a Dart file handle across unrelated callbacks without a defined owner and guaranteed release.
- Verification boundary: source inspection only. No race regression, Flutter execution, Android/iOS build or device verification. Keep the existing restore commit path disabled until the full transaction boundary is implemented and verified.
- Next: trace all production callers of the preflight service and restore execution coordinator; map the complete mutation sequence; then implement a single owned transaction lock and deterministic competing-operation tests. Keep PR #1 open, draft and unmerged; do not start M211.

- Additional production-wiring audit (2026-12-11): the current `ProfileBackupRestoreScreen` builds the normal restore path from `ProfileRestoreCommitReadinessCoordinator` and `ProfileRestoreExecutionCoordinator`. That path requires the target profile and local database/receipt keys to already exist; it does not call `CrossDeviceProfileRestorePreflightService`, `ProfileRegistrySnapshotInstallationService.installOnNewDevice()`, `ProfileDatabaseKeyInstallationService.installPortableKey()` or `ProfileReceiptKeyInstallationService.installPortableKey()`. The database/receipt installation services themselves require the profile registry and database key to be present first. Thus the audited UI path is not a complete new-device restore flow, and no end-to-end lock can be correctly placed there until the intended new-device entry point and its wiring are identified. Do not treat the existing local-profile restore UI as evidence that cross-device restore is integrated.


### Build #31 verification follow-up (2026-12-11)

- Codemagic Build #31, commit 3c192d2, executed the combined verification script with Flutter 3.38.5 / Dart 3.10.4 and Xcode 26.6. It failed before Android/iOS platform builds. No APK or iOS Simulator artifact was produced by this run.
- Native receipt-tree host test aborted at the second-snapshot stat-failure cleanup assertion. The inspector closes both the initial snapshot stream and the failing second-snapshot stream; the test incorrectly expected only one close. Corrected both related assertions to expect two stream-close calls while retaining one root descriptor close.
- The concurrent BUG-042 installer test exposed same-process lock semantics: OS advisory record locks can be process-associated, so two separate handles in one process are not guaranteed to serialize. Added a static per-absolute-lock-path async queue before the retained OS lock, preserving cross-process locking while serializing same-process callers. Also made recovery-envelope staging filenames unique to prevent temporary-file collisions from concurrent imports.
- Fixed a compile-time type mismatch in test/core/database/sqlcipher_restore_artifact_layout_test.dart: the inspected path is represented as a Directory, while the test creates a regular file at that path.
- Commits: 94859e889f6b9313a36d040ce84151934985d10e; 3058117f927f612480f3d5d9a33168cdb92a5529; 3fac3e529e1748a54af1503f3eb134209b03837f; 34ed3c789b95b1b7b73a58a87dcb329361a84717; 9f776c75e5a561fdcd44d766c7a1d4dbe18888d2.
- Verification boundary: fixes are committed and source-inspected only. They have not been rerun. The actual Build #31 log reports 1,086 Python tests with 68 failures and 16 errors; Dart formatting changed 34 files; analyzer reported 572 info diagnostics; Flutter unit/widget suite ended with 9 failures. Native host runner failed only in the receipt-tree inspection test at the second-snapshot cleanup assertion. These remain open and require classification/fixes. Platform builds were blocked by the shared verification gate. Do not claim any pass from these corrections.
- Next: rerun targeted BUG-042 installation/recovery tests, the receipt-tree native suite and restore-layout Flutter test on Codemagic; then classify all Python source-contract failures and analyzer diagnostics before another full combined Android+iOS build. Keep PR #1 open, draft and unmerged; do not start M211.


### Build #31 source-contract test corrections (2026-12-11)

- Three Python source-contract tests were stale against the committed implementation: account balance formatting had been split across lines; cross-device installation now uses the resumable installOrResumeOnNewDevice path rather than the former installAndRecoverOnNewDevice call; and the restore failure Dart test uses a multiline test() declaration. Updated the contracts to normalize whitespace, assert the current resumable ordering, and locate the multiline test with a regular expression.
- Commits: account currency contract `8816656c57dbb5b30c47c3b4b26b91952dc579b7`; cross-device resumable preflight contract `57c26726ea3b065c096bc98ddf922266a4f1b9fe`; restore failure contract `c8d29483e880897b481bf09f0b79bf77de615f8d`.
- Verification boundary: test source updates only. The Python suite has not been rerun; no reduction in the recorded Build #31 failure count is claimed.


### Build #31 native journal contract follow-up (2026-12-11)

- The Build #31 Python error output showed four `test_restore_compensation_native_durable_journal.py` errors caused by assertions targeting the pre-extraction implementation (`writeAll` and direct write/fsync calls inside `AppDelegate.swift` / `MainActivity.kt`).
- Current production implementation uses `RestoreDurableJournalWriteCoordinator` in Swift and `DurableJournalWriteCoordinator` plus `AndroidJournalWriteOperations` in Kotlin. The adapters supply platform write, file-sync and parent-directory-sync operations; the coordinators own partial-write/retry/order behavior.
- Updated the four source-contract tests to verify this actual production composition and its ordering rather than requiring deleted inline helper names.
- Commit: `ce6efe29ea12d8e0b94603523816135f7ce11bd8`.
- Verification boundary: test-source correction only. No Python rerun, native compilation, iOS host test rerun, Flutter test or Android/iOS build is claimed. Other Build #31 failures/errors remain unresolved and must be classified against current source.


### Build #31 Python source-contract follow-up (2026-12-11)

- Current branch head after the latest test-contract alignment: `71d10ef154bd9f0fe047669bf01f608c44cf5866`.
- The 16 Python `ERROR` entries in Build #31 have now been traced. Four native journal errors were addressed in `ce6efe29`; the cross-device resumable installer contract was addressed in `57c26726`; eleven additional source-contract corrections were committed in `71d10ef`.
- The eleven corrections do not change finance, profile, backup or restore production behavior. They update tests to match the current multiline transaction update, current profile session replacement API, current factory `createEmpty` API, current restore coordinator catch, multiline Dart test declarations, multiline preservation executor call and multiline evidence field-count expression.
- Verification remains pending. The Build #31 Python result (1,086 tests, 68 failures, 16 errors) remains the last measured result until the suite is rerun. No Android APK or iOS Simulator build was produced by Build #31.
- Priority: P0 verification blocker. Rerun Python suite on exact HEAD; then triage all remaining failures and the formatter/analyzer/Flutter failures before another full combined platform build. Keep PR #1 draft and unmerged; do not start M211.


### Pre-build diagnostic workflow (2026-12-11)

- Added Codemagic workflow `my-money-manager-prebuild-gates` to run all independent pre-build checks without building APK/iOS artifacts and to retain the full log plus exit code.
- This avoids spending a full Android+iOS build on a known pre-build failure. It does not replace the combined build and does not produce app artifacts.
- Next action: run this diagnostic workflow on the latest branch HEAD. Fix each remaining failure from its artifact log. Only after it passes should `my-money-manager-cloud-build` be run for both Android and iOS.
- Status: P0 verification blocker remains open until the diagnostic passes and the subsequent combined platform build succeeds.


### Build #31 receipt-tree fault-injection targeting correction (2026-12-12)

- Re-inspected the exact failing assertion in `tools/native_inspector_host_tests/restore_receipts_tree_inspection_core_test.cpp` and the production inspector in `android/app/src/main/cpp/restore_receipts_tree_inspection_core.h`.
- The test intended to inject an error while the second directory snapshot stats `receipt.db`, then assert that both snapshot streams were closed. However, the injection counter fired on call 2, which is the opened-file identity revalidation during the entry-inspection loop, before the second snapshot begins. Therefore only the first snapshot stream had been opened/closed, and the expected close count of 2 was invalid for the path actually exercised.
- Corrected the fault-injection trigger to call 3: first snapshot observation, opened-file identity revalidation, then second-snapshot observation. This makes the test reach the intended second-snapshot failure/cleanup branch and keeps the two-close expectation meaningful.
- Commit: `bce4d8d07055c6ff82f511e8596973722256664b`.
- Status: FIX IMPLEMENTED, NOT TESTED. The commit diff was inspected through GitHub. The native host runner has not yet been rerun, so do not claim the assertion now passes. This correction changes only test fault targeting, not production receipt-tree behavior.
- Next: run the focused native receipt-tree host test first, then the complete native host runner. If it passes, continue to classify the remaining Python failures, Flutter widget failures and analyzer diagnostics from Build #31. Do not start a new platform build until all pre-build gates pass.


### BUG-001 existing-install unlock TextField disposal follow-up (2026-12-12)

- The Build #31 Flutter log records a failure in `successful app unlock navigates to profiles for explicit database reopen`, with Flutter's `EditableTextState.dispose` asserting `unfinished batch edits: 1` while the existing-install password field is removed during navigation.
- Source trace: `AppLockScreen._unlockPassword()` awaited credential verification and navigated via `widget.onUnlocked()` while the password TextField could still own the active keyboard/IME connection. The first-launch setup path already unfocuses before navigation; the existing-install unlock path did not.
- Added `FocusScope.of(context).unfocus()` after successful verification and before invoking the navigation callback, so the IME is asked to close before the TextField is disposed.
- Commit: `1ae51fff2b4033110f3dac0a0d5b52bdb86b9b33`.
- Status: FIX IMPLEMENTED, NOT TESTED. This is a source-based root-cause correction consistent with the observed stack trace. The targeted widget test and physical Android keyboard flow must be rerun before marking TESTED or DEVICE VERIFIED.


### Build #31 Flutter failure triage and test-fixture corrections (2026-12-12)

The exact Build #31 Flutter test log ends at +889 with 9 failing tests. The nine [E] entries are: simultaneous snapshot installers; SQLCipher restore artifact layout; two profile-session replacement tests; native journal newline assertion; existing-install unlock navigation; category duplicate fixture; notification schema version; budget currency schema version. Source inspection separated production lifecycle handling from test-fixture/contract errors:

1. `session lock during replacement never reactivates a closed handle`: the future was not observed until after the asynchronous close completed, allowing the expected StateError to surface as an unhandled test-zone error. The test now attaches `expectLater` immediately before triggering the lifecycle race.
2. `replacement retains both handles when previous profile close fails`: the injected close failure was assigned to the newly created handle, while production closes the previous handle first. The fixture now injects the failure into the previous handle.
3. `native journal creation persists exact initial prepared snapshot`: the assertion expected the two-character literal backslash-n rather than an actual newline terminator. The test now asserts `endsWith('\\n')` in Dart source (newline character).
4. `successful app unlock navigates to profiles for explicit database reopen`: production AppLockScreen now unfocuses before navigation (see BUG-001 follow-up above).
5. `same name is allowed under a different parent or category kind`: the fixture seeded an income root named Other, then attempted to create another income root named Other, which is correctly a duplicate. The seed is now an expense root, so the test exercises same-name/different-parent and same-name/different-kind behaviour.
6. `schema v18 keeps profile-scoped notification defaults` and 7. `schema v15 adds currency to existing budgets with INR compatibility`: both tests incorrectly asserted the current schema version was 18. The schema is version 19 because the later category-seed migration is present; assertions were updated to 19 while retaining the version-18 and version-15 migration checks.

Test correction commits: `d2976db3708df513cf8e90a45c1d913de7c0840a`, `70e38e28821d8b057299361d728a4076ac5f5c13`, `f8ec4bc1c64e8f8d4b3baf42fb2e80f43fb5ccef`, `f4c6fb5d65a0dee5391e5113d991f8efea60fb3e`, `42217caa664c7492f71c1a473ef7d249ad2838d2`, `90dbba56c9d6da00ea88d0736caca14393efe8d4`.

Status: FIX IMPLEMENTED / TEST FIXTURE CORRECTED, NOT TESTED. No reduction in the seven-failure count is claimed until the full Flutter suite is rerun on the new branch head. The separate 69 Python failures, one Python error and 571 analyzer info diagnostics remain open.


### Build #31 Python source-contract follow-up (2026-12-12)

- The single Python suite ERROR was caused by a source-contract test searching for a rollback comment that had been replaced during the production coordinator refactor. The production guard `if (liveGenerationAuthenticated) rethrow;` is present before the current `// Compensate each resource independently.` rollback boundary. Updated the test to anchor to the current boundary instead of the removed comment. Commit: `d69a16370d27d35953ca70fca2f6cd7337d6f265`.
- Updated the notification schema Python contract from v18 to v19 and corrected its regex assertion to match the actual v19 marker in the Dart schema test. Commit: `9d4b08f10fe875622308ba31a15e3444ec5bcf8f`.
- Updated the account-currency source contract to account for the actual line break immediately after `_money(`; the normalized expression itself remains unchanged. Commit: `d8f22de8435db574f5cf6532d1b7a138a86439b2`.
- Status: test-only source-contract corrections, NOT TESTED. The measured Python result remains 69 failures and 1 error until rerun. Do not report a reduced failure count yet.


### Build #31 log baseline corrected after direct Library re-read (2026-12-12)

- Re-read the full original Codemagic log `run_flutter_checks_and_build_android_plus_ios_simulator.log (23).txt` rather than relying on earlier chat summaries.
- Exact measured baseline: Python tooling: 1,086 tests, 68 failures, 16 errors; native host runner: one runtime failure in receipt-tree inspection at the second-snapshot cleanup assertion; Dart formatter: 34 files changed; analyzer: 572 info diagnostics and exit 1; Flutter unit/widget suite: 9 failures (progress ended at +889 -9). Android/iOS platform builds were blocked by the failed pre-build gates and no artifacts were produced.
- The nine Flutter [E] entries are: simultaneous snapshot installers; SQLCipher restore artifact layout; two profile-session replacement tests; native journal newline assertion; existing-install unlock navigation; category duplicate fixture; notification schema version; budget currency schema version. The last seven were previously source-inspected and corrected in commits recorded above; the simultaneous installer and SQLCipher layout cases also have follow-up source corrections in the branch history. None has been rerun after correction.
- The earlier BUG_REGISTER wording claiming seven Flutter failures, 69 Python failures/one error, or 571 analyzer diagnostics was inaccurate and is superseded by this measured log baseline.
- Status: all correction commits remain UNVERIFIED until the pre-build workflow is rerun on the exact current branch HEAD.


### Build #31 simultaneous installer and unlock Overlay root-cause follow-up (2026-12-12)

- Simultaneous snapshot installer failure: the original log shows both installers racing to rename the same fixed `registry_recovery.import.tmp`, causing `PathNotFoundException`. Current `RegistryRecoveryManager.importRecoveryEnvelope()` stages each import under a cryptographically random suffix (`registry_recovery.import.<random>.tmp`), and `EncryptedFileProfileRegistryStore.withSnapshotInstallationLock()` serializes same-process callers with a per-absolute-path queue plus the retained OS lock. Both safeguards are present in current branch source. Status: SOURCE FIX PRESENT, NOT RERUN.
- SQLCipher restore artifact layout test: the original analyzer/test log shows a compile-time type mismatch because a `File` was passed where the inspector requires a `Directory`. Current test creates a `Directory` object and writes the fixture file at that directory path, preserving the intended invalid-root test. Status: TEST FIX PRESENT, NOT RERUN.
- Existing-install unlock Overlay failure: the original log shows `No Overlay widget found` during focus notifications, followed by `EditableTextState.dispose` reporting `unfinished batch edits: 1`. Production root cause: `AppSessionGate` is mounted by `MaterialApp.router.builder`, which is above GoRouter's Navigator Overlay. Its lock TextField therefore lacked an Overlay ancestor when the IME focus connection was closed. Added a stable `_SessionOverlayHost` around the gate using a retained `OverlayEntry`, and mark the entry dirty when the child changes. This gives the gate's lock/setup TextFields a real Overlay ancestor while keeping the GoRouter Navigator and its own Overlay nested normally. The existing successful-unlock widget test exercises this production composition.
- Overlay commits: `b7477d1418a2a655910c67010e005d3fd3c7afa7` and formatting follow-up `4464af5d78033a91e743ec4c3f76e07d12203bc5`. Existing AppLockScreen unfocus-before-navigation correction remains at `1ae51fff2b4033110f3dac0a0d5b52bdb86b9b33`.
- Verification: all three cases are FIX IMPLEMENTED / NOT TESTED. Do not mark the concurrent install, SQLCipher artifact layout, or unlock navigation cases closed until targeted Flutter tests and the full pre-build gate pass on the same exact HEAD.


### BUG-043 final promoted receipt-tree safety gate (2026-12-12)

- Source audit found a missing final-state predicate in `restore_receipts_directory_transaction_core.h`: `ValidAfterPromote()` required descriptor-relative no-follow inspection and descriptor revalidation, but did not require `all_tree_entries_safe` even though the C/O/S transaction design requires recursive tree safety after the S→C promotion.
- Consequence: the coordinator could accept the final canonical directory based on root/parent identities while the final recursive tree-safety evidence was false. This is a production-shared coordinator contract defect, not a stale test assertion.
- Fixed `ValidAfterPromote()` to require `v.all_tree_entries_safe` in addition to all existing identity, same-filesystem, descriptor-relative and revalidation conditions. Commit: `1315828bcbcd16b2b936295d10e000626b3a9fd0`.
- Added a production-shared C++ host regression case that injects unsafe final-tree evidence on the third inspection (after preflight and post-preserve) and requires manual review, no successful install result, preservation of C/O/S evidence, and a manual-review journal transition. Commit: `131060bf498296f625df37247e65773e8ff4cbc3`.
- Status: SOURCE + REGRESSION TEST COMMITTED, NOT EXECUTED. The current environment does not have the project checkout/NDK host runner; GitHub Actions must remain unused. Run the registered native host suite through the Codemagic pre-build gate when ready. Do not close BUG-043 until this regression and the complete native host runner pass.


### BUG-044 nested receipt-tree snapshot cleanup accounting (2026-12-12)

- Inspected the attached independent pre-build log `run_all_independent_pre_build_checks_and_retain_full_log.log.txt`. The registered native host runner passed the filesystem inspector, journal fault-injection core, receipt-directory transaction core, and receipt-entry inspection tests, but aborted in the receipt-tree inspection test at `g_directory_close_calls == 2` (source line 250 in that run).
- The earlier call-count correction to inject the receipt stat error on call 3 was correct, but the cleanup assertion still counted only the root directory's two snapshots. The fixture also recursively inspects the nested directory, which opens and closes its own before/after snapshot streams. The correct total is four stream-close attempts: root-before, nested-before, nested-after, root-after (the failing stream).
- Corrected both second-snapshot cleanup assertions to expect four closes. Added a targeted close-failure injection on close call four, rather than failing every nested/root stream close, so the earlier root second-snapshot stat error remains the primary error and the intended cleanup branch is reached.
- Commit: `1eac8ec62c0db2af6e2aa42e704447146ea65254`.
- Verification: source/test committed, NOT EXECUTED. The current environment cannot resolve GitHub hosts and has no project checkout/native host toolchain. Do not claim the host test passes until Codemagic reruns the native host runner on the exact branch HEAD.


### BUG-045 native journal channel mock swallowed a matcher failure (2026-12-12)

- Reviewed the attached Flutter test failure for `native journal creation persists exact initial prepared snapshot`. The mock MethodChannel handler called Flutter's `expect(..., endsWith('\\n'))` inside the asynchronous platform callback. A matcher failure was caught by the MethodChannel/test messenger and surfaced to the caller as a `PlatformException`, obscuring the real assertion and incorrectly making a valid journal create appear to fail.
- Fixed the test to capture the supplied journal contents in the mock callback, decode/check the prepared snapshot there, and assert the trailing newline after `createExclusive()` returns. Production journal serialization was not changed.
- Commit: `c6d4499f04cd8d95667626dacb7f77405b319006`.
- Verification: test source committed, NOT EXECUTED. Re-run this focused Flutter test and the complete Flutter suite on Codemagic before closing BUG-045.


### BUG-046 reconciler source-contract tests duplicated journal protocol logic (2026-12-12)

- The independent pre-build log showed three failures in `test_restore_compensation_crash_recovery_reconciler.py`. Those tests expected the reconciler itself to contain `currentOps`, `resolvedByCompletion`, and legacy error strings.
- Current production design intentionally centralizes exact monotonic-prefix, intent/completion, and manual-preservation validation in `CompensationTransactionJournal.isValidSuccessor()`. The reconciler validates every adjacent snapshot by calling that protocol method. Runtime Flutter tests cover skipped transitions and interrupted in-flight operations.
- Updated the Python source-contract tests to assert the reconciler's delegation and the protocol's actual monotonic-prefix/completion/manual-preservation rules, plus the relevant runtime test cases. No production behavior was changed.
- Commit: `3b11ad09aa3adedb753a81f5d321d43f3cb49d66`.
- Verification: source-contract test update committed, NOT EXECUTED. Do not mark these tests passing until the Python tooling suite is rerun on exact HEAD.


### BUG-047 held profile-lock descriptor must survive pathname replacement

- Extended the native host regression test to exercise a real duplicated file descriptor and a replaced pathname. The original held descriptor must continue to identify the original inode and must not be confused with a newly created file at the same path.
- Test commit: `f832d8c87073ae9a139f20799bc98942ee3e315c`.
- Focused host test compiled and executed successfully from the reviewed source mirror with C++17, `-Wall -Wextra -Werror`, and `-O2`.
- Status: focused test PASS only. Full native host runner, Android NDK/JNI build and device verification remain pending. Do not close this item until the complete suite and platform checks pass on the exact HEAD.


### BUG-048 C/O/S coordinator journal transition edges were not cross-validated

- `ValidBinding()` previously checked each transition's phase, size and non-empty snapshots independently, but did not require the four transitions to form the expected journal branch. A stale or mismatched edge could reach lock verification and fail only during a later append, potentially after directory mutation for a post-intent mismatch.
- Added preflight binding rules: pre-intent manual review branches from the same previous snapshot as intent; completion and post-intent manual review both branch from intent's next snapshot; alternative manual/forward successor snapshots must not be identical.
- Added four host regression cases requiring invalid edge bindings to be rejected before lock verification or filesystem I/O.
- Commits: `144a85eb5324dc2ad54106101333981b461f62c4` and `2df9f981cd1fa0b57373d14adfed115fb722bc7f`.
- Status: SOURCE + TEST COMMITTED, NOT EXECUTED. The full native host runner and platform integration remain pending. Do not mark verified until the registered runner passes on the exact HEAD.


### BUG-048 follow-up: journal branch snapshot collisions

- Extended the journal binding guard to reject a pre-intent manual-review successor that collides with either the forward completion successor or the post-intent manual-review successor.
- Added two regression cases requiring rejection before lock verification and all filesystem operations.
- Commits: `c988e93111e75e1b1174bcab399d15a9bbe5e5aa` and `95cea783a03baa1e6b59ead7c596a3c150cf8a39`.
- Status: SOURCE + TEST COMMITTED, NOT EXECUTED. Full native host and platform checks remain pending.


### BUG-048 follow-up: reject stale-head manual recovery snapshot

- The post-intent manual-recovery successor is now forbidden from reusing the original pre-intent journal head. This prevents a recovery branch from appearing to rewind to an older journal snapshot.
- Added a regression case requiring rejection before lock verification or filesystem I/O.
- Commits: `9f4c55a4c14f7f216dd1dfb076691c0573cf0110`; `7ff4a66f9495d486af3edd6ef0c1978f61d5f2f0`.
- Status: committed, NOT EXECUTED; full native/platform checks remain pending.


### BUG-049 Android/iOS held profile transaction lock release failure is not state-safe (2026-12-14)

- **Priority:** P0 / M210 release blocker.
- **Status:** PARTIAL FIX IMPLEMENTED / ANDROID RELEASE PATH ONLY / NOT TESTED / IOS AND ACQUISITION CLEANUP STILL OPEN.
- **Android source finding:** The previous `releaseProfileTransactionLock()` used nested `finally` blocks and removed the held-lock map entry even if `FileLock.release()` or stream close failed. That discarded ownership evidence when release outcome was uncertain.
- **Android correction (2026-12-15):** Added `HeldProfileTransactionLockRelease`, a small production helper now called by `MainActivity.releaseProfileTransactionLock()`. It runs release -> close -> ownership removal in strict order. Any thrown release or close error stops the sequence immediately. The held map entry is removed only after both operations return successfully. The helper never retries close and never silently drops the record after an exception.
- **Android regression tests added:** success ordering; injected lock-release failure must not close the stream or remove ownership; injected stream-close failure must not remove ownership or retry close. Test source is committed but has NOT been executed.
- **Commits:** helper `bdd0a526bd9b95dc48798adc074c655545326ed7`; tests `25670331b4e3885fef81896f60c244cc99169ec8`; production wiring `672653a23a70cf84da8217e8d3d7e5302b9398a3`.
- **Remaining Android work:** acquisition catch cleanup still swallows `FileLock.release()` failure and closes the stream without retaining an ownership record. This remains unresolved and requires an injected acquisition lifecycle design.
- **iOS source finding remains unresolved:** `releaseProfileReceiptsTransactionLock()` still attempts unlock, closes the descriptor, and removes its map entry before checking either result. The iOS acquisition catch still ignores unlock/close outcomes. No iOS production correction or tests have been committed for this bug.
- **Impact:** The Android release path now preserves the in-process map record when release/close throws, but this is not proof of cross-process lock behavior or end-to-end durability. The overall two-platform lock lifecycle is still unsafe/incomplete until iOS and acquisition cleanup are fixed and fault-injected.
- **Required remaining tests:** acquisition-stage failure after OS lock acquisition; iOS unlock failure; iOS close failure; repeated release; wrong profile/transaction; lock path replacement; descriptor invalidation; verify in-process ownership state and cross-process exclusion. Tests must exercise the exact production coordinator.
- **Safety:** Do not enable restore installation, rollback, profile unlock or recovery-artifact deletion. Do not mark BUG-049 closed or M210 complete based on this partial Android change.


### BUG-050 M210 held-lock bridge is not connected to a production C/O/S transaction coordinator (2026-12-15)

- **Priority:** P0 / M210 release blocker.
- **Status:** SOURCE AUDIT CONFIRMED / NOT IMPLEMENTED / NOT TESTED.
- Android exposes MethodChannel acquire/release operations for the profile transaction lock. Its only native descriptor verification helper, `verifyHeldProfileLockDescriptorReadOnly()`, is annotated `@Suppress("unused")`, is not registered as a MethodChannel operation, and only invokes the read-only JNI identity probe. No Android C/O/S transaction entry point exists in `MainActivity.kt`.
- The Android C++ `restore_receipts_directory_transaction_core.h` accepts an injected `Operations` implementation and calls `VerifyCallerHeldProfileLock`, but the production Kotlin/JNI filesystem adapter and coordinator invocation are absent.
- iOS exposes MethodChannel acquire/release operations, but the reviewed `AppDelegate.swift` has no matching held-lock descriptor verification bridge and no C/O/S directory transaction invocation.
- The Dart wrapper files `restore_compensation_android_profile_transaction_lock.dart` and `restore_compensation_ios_profile_transaction_lock.dart` were inspected. The related Dart adapter/capability files and recovery screens inspected in this audit contain no references to either wrapper class. This is a scoped source audit, not a claim that every file in the repository was exhaustively searched.
- The Dart capability contract correctly reports `nativeAdapterImplemented = false`, `androidVerified = false`, `iosVerified = false`, and all mutation permissions false. The C/O/S state-machine specification also states that no production coordinator owns/enforces the lock-held sequence.
- **Impact:** Passing the portable C++ fake-operations tests cannot prove production Android/iOS transaction safety. The native core is not the production path yet, and the existing lock bridge is not an end-to-end transaction coordinator.
- **Required work:** Implement Android JNI operations using the already-held Kotlin lock descriptor (never acquire a second lock), implement an equivalent iOS Darwin adapter and descriptor-identity verification, and invoke the exact shared transaction orchestration from production after durable journal binding. Ensure the profile lock remains held for the entire C/O/S sequence and obeys the core's caller-may-release/caller-must-retain result.
- **Required tests:** Inject every filesystem/journal/lock boundary through the exact production coordinator on both platforms; assert C/O/S identities, journal state, ownership map and cross-process exclusion. Run Android JVM/JNI/NDK tests and iOS host/Darwin tests before platform builds and device interruption tests.
- **Safety:** Keep canonical replacement, rollback, profile unlock and recovery-artifact deletion disabled. Do not mark M210 complete or start M211 until the production path and all gates pass.


### BUG-049 follow-up: iOS release ordering corrected (2026-12-15)

- Added production helper `RestoreHeldProfileTransactionLockReleaseCoordinator` to `ios/Runner/AppDelegate.swift` and wired `releaseProfileReceiptsTransactionLock()` through it.
- Strict sequence: unlock descriptor, close descriptor, then remove the ownership-map entry. If unlock throws, close and map removal do not run. If close throws, map removal does not run. Failed close is not retried due ambiguous descriptor state / possible descriptor reuse.
- Added three Swift host fault-injection tests against the exact extracted production helper: success order; unlock failure retains ownership and skips close; close failure retains ownership and is attempted once only.
- Updated `tools/ios_journal_host_tests/run_host_tests.sh` to extract the production helper and execute the new test binary.
- Local focused Swift compile/run result: `3 iOS held-lock release fault-injection tests passed`. This is a standalone focused run of the same helper/test logic, not the repository's full host runner or an iOS/Darwin device test.
- Status remains PARTIAL FIX / NOT TESTED END-TO-END. Android and iOS acquisition-failure cleanup, full host runner, platform builds, and cross-process/device checks remain open. BUG-049 remains OPEN.


### BUG-049 follow-up: iOS acquisition cleanup now retains uncertain ownership (2026-12-15)

- Replaced the iOS held-lock value record with a reference record that stores explicit lifecycle state: lockHeld, closeAttempted, descriptorClosed.
- Routed all post-open acquisition failure paths through RestoreHeldProfileTransactionLockLifecycle.cleanupFailedAcquisition.
- If unlock fails, retain the lock and descriptor in heldProfileReceiptsLocks; do not close the descriptor. A later explicit release may retry unlock safely.
- If close fails, retain the map entry with closeAttempted=true and descriptorClosed=false. The release path refuses to retry close, preventing an ambiguous descriptor close from accidentally acting on a reused descriptor.
- Ownership is removed only after successful/known descriptor closure. The original acquisition failure remains the returned error even when cleanup also fails.
- Added four fault-injection tests and registered them in tools/ios_journal_host_tests/run_host_tests.sh.
- Focused local Swift harness passed the lifecycle cases. Full repository host tests, iOS Simulator build and device/cross-process verification are NOT RUN.
- Android acquisition failure cleanup remains open. BUG-049 remains OPEN and is not a release sign-off.


### BUG-049 follow-up: Android acquisition-failure ownership retention (2026-12-15)

- Added `HeldProfileTransactionLockLifecycle` and wired Android acquisition/release paths to explicit lock-held, close-attempted and descriptor-closed state.
- All post-`FileOutputStream` acquisition checks now run inside one guarded block. On acquisition failure, a failed lock release retains the stream and lock ownership record; a successful unlock proceeds to one close attempt.
- A failed close retains the ownership record and is never retried. The original acquisition error remains the reported error. Explicit release may resume a failed unlock, but will not retry an ambiguous close.
- Added four Kotlin fault-injection tests for failed-unlock retention/resumption, failed-close no-retry, successful cleanup and no repeated cleanup.
- A local standalone Kotlin harness covering the four lifecycle behaviors passed. This was not the repository JUnit/Gradle suite and does not verify Android framework behavior.
- Android acquisition cleanup is now implemented in source but remains NOT VERIFIED by repository tests, Android build, device or cross-process tests. Constructor failure immediately after `Os.open` and native descriptor behavior still require platform validation.
- BUG-049 remains OPEN / PARTIAL FIX / NOT DEVICE VERIFIED. Do not enable restore mutation or mark M210 complete.


### BUG-049 follow-up: Android raw descriptor construction failure (2026-12-15)

- Moved `FileOutputStream(lockFd)` construction into an explicit guarded path immediately after `Os.open`.
- If stream-wrapper construction fails, the raw descriptor is closed once. If that close fails, a raw-descriptor ownership record (without a stream or lock) is retained in the same ownership map; release refuses to retry the ambiguous close, and native lock use cannot proceed through this record.
- The ordinary stream-backed acquisition path continues to retain lock/stream ownership on failed unlock or close.
- Added a fifth lifecycle fault-injection test for raw descriptor close failure after stream-wrapper construction failure.
- Standalone local Kotlin harness executed five lifecycle test cases successfully. This is not the repository JUnit/Gradle task, Android compilation, JNI test or device test.
- BUG-049 remains OPEN / PARTIAL FIX / NOT DEVICE VERIFIED. Full repository tests, Android build, and cross-process/device verification remain required.


### BUG-050 safety containment update (2026-12-15)

- Source audit confirmed the profile backup/restore UI still reaches the legacy `BackupRestoreCommitCoordinator`, whose receipt-directory path-based rename/copy and compensation logic is not the M210 production C/O/S transaction coordinator.
- Added `RestoreDestructiveExecutionGate` with a compile-time `enabled = false` value and no caller/runtime override.
- Wired the gate as the first operation in `BackupRestoreCommitCoordinator.commit`, before validation, filesystem reads, journal writes, database backup/restore, receipt renames, rollback or cleanup. This blocks the legacy destructive restore path on both Android and iOS.
- Added a Flutter test asserting the gate remains disabled and throws. Test source is committed but has NOT been run; no Dart test, analyzer, formatter, APK, iOS Simulator or device result is claimed.
- This is a safety containment change, not the production C/O/S implementation. Native adapters and exact production coordinator wiring remain missing. BUG-050 remains OPEN / P0 / M210 RELEASE BLOCKER. Do not enable the gate until every M210 acceptance gate passes.


### BUG-050 follow-up: portable C/O/S core fault-boundary tests (2026-12-15)

- Extended the native host test source with four additional injected failure cases: inspection after preserving the canonical directory, selected-directory rename, inspection after promotion, and completion journal append.
- Assertions cover resulting directory layout, manual-review journal append behavior, and lock retention/release disposition.
- These are injected-operation tests of the portable coordinator core, not production JNI/Darwin adapter or physical filesystem fault-injection tests.
- Test source committed; runner not executed. BUG-050 remains OPEN / P0 / M210 release blocker. Destructive restore remains disabled.


### BUG-050 follow-up: production C/O/S adapter integration audit (2026-12-15)

- Re-inspected the live Dart compensation protocol, live-generation preservation executor, Android MainActivity/JNI bridge, iOS AppDelegate/Darwin bridge, portable C/O/S core and capability contract.
- Confirmed the full Dart journal records database preservation, receipt preservation, selected receipts/database installation, verification and rollback. The portable C/O/S coordinator is narrower and handles selected receipt-directory replacement only.
- The current preservation executor stores the live receipt tree as an MMMRCPT1 staged bundle. That bundle is not the selected extracted directory S required by C/O/S. The extraction code and trusted staging output must be traced and bound before native mutation is invoked.
- Android's profile-lock descriptor verification helper remains private and unregistered; the only JNI C/O/S entry is read-only inspection. There is no production JNI `Operations` adapter. Android per-file promotion uses hard-link plus unlink, not directory rename.
- iOS has journal and per-file promotion bridge methods, but no held-lock descriptor verification bridge or C/O/S directory mutation invocation. The existing exclusive rename is for one regular file, not the receipt directory.
- The journal-specific lock does not substitute for the already-held profile transaction lock. Both platform adapters must operate under the exact caller-held descriptor and retain ownership for the complete transaction.
- Full source findings and implementation sequence are recorded in `docs/M210_PRODUCTION_COS_ADAPTER_INTEGRATION_AUDIT.md`.
- Status remains SOURCE AUDIT CONFIRMED / PRODUCTION ADAPTER NOT IMPLEMENTED / NOT TESTED. No test/build pass is claimed. Keep destructive restore disabled and BUG-050 open.


### BUG-050 follow-up: selected receipt staging handoff gap (2026-12-15)

- Source trace confirms the selected backup's receipt tree is staged under Dart temporary `restore_<profileId>.stage/private_receipts/<profileId>`, not under native restore staging.
- Native Android/iOS `syncExtractedReceiptTree` expects a generated `<stem>_receipts_extracted` directory directly under native staging. The selected restore flow does not currently create or sync it.
- The preserved live receipt file `<transaction>_live_receipts.ready` is an `MMMRCPT1` bundle, not a directory and not the selected C/O/S S entry.
- Required handoff: bounded profile-bound exclusive extraction into native staging, symlink/special-entry rejection, no-overwrite writes, deterministic manifest verification, native tree sync, and retain-on-failure semantics. This is staging only, not canonical mutation.
- Production C/O/S remains unimplemented and untested. Gate stays disabled; BUG-050 remains open.


### BUG-050 correction: existing selected-generation staging components found (2026-12-15)

- A recursive source-tree review found existing selected-generation staging, MMMRCPT1 extraction, and native durability-verification components, as well as several preparation/authorization/readiness/preflight classes. The previous note suggesting the decoder/extraction component did not exist was incomplete and is superseded.
- The components are not yet wired into `profile_restore_recovery_screen.dart`; no production orchestration binds their reports to the same profile, transaction, selected choice and journal head.
- The selected-generation staging adapter receives an MMMRCPT1 archive as an input. The archive producer and its binding to the authenticated selected receipt directory remain unverified.
- Current tests inspected do not establish a full real-filesystem + native-channel end-to-end staging pass. No tests were run.
- Status: DART COMPONENTS PRESENT / PRODUCTION ORCHESTRATION NOT WIRED / ARCHIVE PRODUCER BINDING UNVERIFIED / ANDROID JNI + IOS DARWIN C/O/S MUTATION ADAPTERS MISSING. Gate remains disabled; BUG-050 stays open.


### BUG-050 follow-up: selected MMMRCPT1 archive producer added (2026-12-15)

- Added a bounded MMMRCPT1 archive builder for the authenticated selected receipt directory. It emits the same wire format consumed by the existing extraction stager.
- Binds the archive build report to profile ID, transaction filename, normalized source/archive paths, receipt count, total bytes, source manifest SHA-256, archive length/hash and evidence digest.
- Checks the source inventory against the selected-generation fingerprint before serialization, re-hashes each file while copying, and recomputes the full inventory afterwards. Rejects mismatches and archive destinations inside the source tree.
- Archive creation is exclusive and staging-only. Partial output is retained on failure; ambiguous output close is not retried. No canonical mutation capability is exposed.
- Added functional temp-directory test source for the exact MMMRCPT1 layout, stale source rejection and source/output overlap rejection. Tests are committed but NOT RUN because the Flutter SDK/runtime is not available in this work session.
- Remaining: wire the builder into the selected-generation recovery flow; bind its report, staged copy, extraction and native durability report to the same explicit selected choice and six-snapshot journal head; then implement Android JNI and iOS Darwin C/O/S adapters and run all M210 gates. BUG-050 remains OPEN / P0 / M210 RELEASE BLOCKER. Destructive restore remains disabled.


### BUG-001 follow-up: actual backspace-key regression on existing-install lock (2026-12-15)

- Re-read the active AppLockScreen and existing-install widget coverage. The earlier erase/retype test used `TestTextInput.updateEditingValue`, which verifies controller replacement but does not exercise Flutter's keyboard-event handling for Backspace.
- Added a separate existing-install AppSessionGate test that configures a master credential, enters the locked existing-profile path, sends `LogicalKeyboardKey.backspace`, checks the exact controller text, replaces it with a new password, and verifies show/hide does not change the value.
- This is stronger framework-level regression coverage, but it is not a physical Android IME test and does not reproduce the Pixel 6 Pro keyboard/IME implementation. The Flutter test has NOT been run. BUG-001 remains OPEN / FIX IMPLEMENTED / NOT DEVICE VERIFIED.

- **Regression refinement (2026-12-15):** The new existing-install test now explicitly places the caret at the end before sending the hardware Backspace key, then separately feeds an IME deletion edit through Flutter's test text-input channel. It asserts the exact controller contents after both deletion paths and after replacement/show-hide. This still does not emulate the Pixel's real Android IME implementation; device verification remains required.

### BUG-050 follow-up: selected-generation staging chain lacked one binding boundary (2026-12-15)

- **Priority:** P0 restore safety.
- **Finding:** The selected receipt archive builder, native staging adapter, final integrity verifier, evidence binder, extraction stager and native durability verifier existed as separate components, but there was no single boundary reconciling their profile, transaction, selected choice, plan digest, archive identity, canonical/staging paths and journal intent.
- **Fix implemented:** Added a staging orchestrator with two evidence-only phases. Phase A builds MMMRCPT1, stages the selected database/archive, runs final integrity and binds the exact five-snapshot preservation history. Phase B accepts only a preparation matching that binding, extracts the receipt archive and runs native tree durability verification. It has no canonical mutation, journal append, rollback, unlock or cleanup capability. Native sync capability is checked before archive creation.
- **Regression coverage:** Added a blocked-readiness test asserting rejection before any native method-channel call. Test not run. No Flutter compile, analyzer, formatter, Android/iOS build or device result claimed.
- **Remaining:** Recovery screen is not wired to this orchestrator; happy-path and mismatch/fault-injection tests are not yet complete; Android JNI C/O/S and iOS Darwin C/O/S production adapters remain missing. BUG-050 remains OPEN and destructive restore remains disabled.

### BUG-050 follow-up: recovery-screen selected-generation staging integration (2026-12-15)

- **Source integration implemented:** `ProfileRestoreRecoveryScreen._reviewCompensationGeneration` now invokes the existing preservation authenticator/readiness reconciler, selected-generation authorization gate, installation protocol preparer and `RestoreCompensationSelectedGenerationStagingOrchestrator.stageAndBind`.
- The screen re-authenticates the selected candidate after preservation. The gate callback re-authenticates the preserved live artifacts, re-reads the exact five-snapshot journal, re-authenticates the selected candidate and recalculates its source fingerprint before issuing protocol-preparation authorization.
- A second explicit profile-bound typed confirmation is required. It authorizes protocol preparation and private staging only. The recovery card displays the readiness report and staged database/archive/evidence-binding hashes.
- The flow stops at selected database/archive staging and evidence binding. The orchestrator extraction/native-durability phase is NOT yet connected to the screen because it requires a separately authorized receipts-installation preparation tied to the six-snapshot journal-intent boundary.
- No canonical replacement, journal append, rollback, unlock or cleanup was enabled. `RestoreDestructiveExecutionGate.enabled` remains false.
- Source commits: `bdedd3385fc3b5ae34d11188519ab1ef60849fe8`, `0de46fc4ada65940a0f88c3dd5284678c966b492`, `a0267a3317d96443f5ea2543a6b79e84fcf4d2f7`.
- **Verification:** NOT RUN. No Flutter/Dart formatter, analyzer, Flutter tests, Android/iOS builds or device verification are claimed. No end-to-end happy-path/mismatch/fault-injection test for the screen integration has been added or run yet.
- **Status:** PARTIAL IMPLEMENTATION / NOT TESTED / NOT DEVICE VERIFIED. BUG-050 remains OPEN / P0 / M210 RELEASE BLOCKER. Continue with integrated tests and the six-snapshot extraction/durability authorization chain; do not enable destructive restore.

## BUG-051: Android APK delivery coupled to combined platform build result

- **Priority:** P1 High (blocks the user's ability to obtain an Android APK when the combined Android+iOS workflow fails later in its sequence).
- **Status:** WORKFLOW MITIGATION IMPLEMENTED; Codemagic execution and APK verification NOT TESTED.
- **Finding:** The existing `my-money-manager-cloud-build` workflow runs `scripts/verify_flutter.sh --all`, which performs Android and iOS builds in one command. This makes the overall workflow result depend on both platforms even when the immediate deliverable is an Android APK. It also makes the user's APK verification path harder to isolate.
- **Mitigation implemented:** Added `my-money-manager-android-apk-only` in `codemagic.yaml`. It runs the existing full `--android` verification path, so all configured pre-build checks and Android Gradle unit tests must pass before `flutter build apk --debug` is reached. It retains `android-apk-verification.log` and declares the debug APK artifact.
- **Safety:** This does not bypass formatting, analysis, Flutter tests, native/tooling checks or Android unit tests. It does not enable GitHub Actions. It does not change restore safety gates or claim application feature completion.
- **Verification:** YAML structure was parsed locally for the new workflow block. The workflow has not run on Codemagic. No APK or test pass is claimed. The latest Codemagic status record is stale and belongs to an older `main` commit, not this branch.
- **Closure requirements:** Execute this workflow on the exact active branch HEAD; inspect the full retained log; resolve any first failing check at its source; confirm all pre-build and Android unit tests pass; obtain the APK; verify package identity and install/launch on the target Android device. Keep open until these results are recorded.

## BUG-051 follow-up: Android configuration preflight was not wired into the build command

- **Finding:** `tooling/android_build_preflight.py` and its unit tests existed, but `scripts/verify_flutter.sh --android` never invoked it. The presence of a standalone test suite therefore did not protect the actual Codemagic Android build path.
- **Fix implemented:** `build_android()` now invokes the read-only preflight after wrapper preparation and before Android Gradle unit tests and APK compilation. This checks the configured application namespace/ID, wrapper distribution and files, MainActivity package, notification manifest declarations, desugaring, Android SDK path, Flutter, Java and ADB.
- **Regression guard:** Added an ordering assertion to `test/tooling/test_android_build_preflight.py`. It verifies wrapper preparation -> preflight -> Gradle tests -> APK build.
- **Status:** FIX IMPLEMENTED; regression test NOT RUN; Codemagic/device verification NOT DONE. Do not mark tested or closed.

## BUG-052: Native host runner failure-injection regression expected the wrong suite counts

- **Priority:** P1 High (the regression check itself would fail the shared pre-build gate even when the native runner correctly attempted all suites).
- **Status:** FIX IMPLEMENTED; regression test NOT RUN.
- **Finding:** `tools/native_inspector_host_tests/run_host_tests.sh` contains seven independent native suites. Its failure-injection test expected six compile attempts and five executable attempts. With one injected compile failure, six binaries should still be compiled/executed; the previous expected counts did not match the runner's actual seven-suite inventory.
- **Fix implemented:** Updated `tools/ci_tests/test_native_host_runner_aggregates_failures.sh` to expect seven compile attempts and six executable attempts. The injected compiler failure and injected runtime failure remain independently asserted.
- **Verification:** Source counts were reconciled against the seven explicit `compile_and_run` invocations. The shell regression test has not been executed. Do not mark TESTED or CLOSED until it runs in the pinned CI environment.



### BUG-051 follow-up: incomplete Gradle wrapper repair

- **Priority:** P1 High.
- **Finding:** The wrapper repair helper did not check or restore `gradle-wrapper.properties`, although the Android preflight requires it. A partially missing wrapper could remain unrepaired and block the build.
- **Fix implemented:** Require wrapper script, JAR and properties file for the fast path; copy all three from the pinned Flutter SDK template when repair is needed.
- **Regression guard:** Added a source-contract test for the properties-file guard and copy operation.
- **Status:** FIX IMPLEMENTED; test and Codemagic verification NOT RUN. This is not a verified Android build.


### BUG-051 follow-up: incomplete Android SDK component preflight

- **Priority:** P1 High.
- **Finding:** A valid SDK root directory alone does not prove that the configured compile SDK 36, CMake 3.22.1 and an NDK package are installed. Gradle could fail after the previous preflight reported ready.
- **Fix implemented:** Added read-only presence checks for all three SDK components and updated the mock SDK fixture/regression assertions. NDK version matching to Flutter's resolved NDK version remains outside this check.
- **Status:** FIX IMPLEMENTED; tests and Codemagic verification NOT RUN.


### BUG-051 follow-up: exact Flutter-selected NDK required

- **Finding:** The previous preflight accepted any installed NDK directory even though the app Gradle file delegates to `flutter.ndkVersion`.
- **Fix implemented:** Resolve the expected NDK from the Flutter Gradle extension in the SDK selected on PATH and require an exact installed version; legacy ndk-bundle is accepted only with a matching source.properties revision.
- **Regression coverage:** Matching NDK 28.2.13676358 accepted in the complete fixture; mismatching NDK 27.0.12077973 rejected.
- **Status:** FIX IMPLEMENTED; Python tests and Codemagic verification NOT RUN. Keep BUG-051 open.


### BUG-051 follow-up: protect iOS native source during scaffold generation

- **Finding:** The iOS build script generates a missing Xcode project using `flutter create`, while the existing Runner directory contains custom `AppDelegate.swift` native restore implementation and app resources. These must survive scaffold generation.
- **Fix implemented:** Back up and restore the complete existing `ios/Runner` tree, iOS 15 Podfile, and tracked AppFrameworkInfo.plist after scaffold generation, including the failure path. Do not restore generated transient Flutter configuration.
- **Regression guard:** Added source-contract test for preservation/restoration and Flutter NDK source parsing.
- **Status:** FIX IMPLEMENTED; tests, shell syntax, scaffold generation and iOS build NOT RUN. Keep open.


### BUG-050 follow-up: production native transaction is absent from both platform build graphs (2026-12-16)

- **Priority:** P0 M210 release blocker.
- **Finding:** The Android CMake shared library currently compiles only `restore_fs_inspector.cpp`. The C/O/S coordinator header `restore_receipts_directory_transaction_core.h` is not compiled into the production library and has no JNI entry point. The Kotlin held-lock descriptor helper and C/O/S read-only inspection helper are private, unused seams, not a transaction adapter. iOS registers separate lock/journal/file-promotion methods but no C/O/S directory transaction; its `renamex_np(RENAME_EXCL)` implementation is file-level promotion, not the required whole-directory replacement.
- **Impact:** Existing C++ host tests and source declarations do not establish that either production platform can execute the C/O/S transaction. No claim of Android or iOS adapter implementation is valid yet.
- **Next required source work:** (1) add an Android JNI adapter translation unit and include it in CMake; (2) bind it to the exact caller-held Kotlin lock descriptor; (3) reuse the existing Kotlin durable journal append coordinator with the exact expected-previous-snapshot checks; (4) return and enforce the C++ lock disposition; (5) implement the equivalent iOS Darwin adapter and lock-held invocation; (6) run production-shared failure-injection tests on both platforms.
- **Status:** AUDIT FINDING CONFIRMED FROM BRANCH SOURCE; NO PRODUCTION FIX YET. No tests/builds/device checks were run during this audit. Keep destructive restore disabled.

### BUG-050 follow-up: Android source adapter integrated, runtime and iOS gates still open (2026-12-16)

- **Priority:** P0 M210 release blocker. **Status:** OPEN.
- **Android source changes now present:** `restore_receipts_directory_transaction_jni.cpp` is included in CMake and invokes the shared C++ `Run(Operations&, Binding)` coordinator. Its adapter calls the existing Kotlin held-lock verifier, descriptor-relative C/O/S inspector, durable journal appender and two no-replace rename primitives. It returns the shared coordinator's lock disposition; the original held lock is not released by the helper.
- **Identity handoff correction:** the last C++ coordinator inspection's canonical-parent, staging-parent and selected source identities are passed to Kotlin, compared with a fresh read-only inspection, then passed unchanged to native rename. The returned parent identities are compared again.
- **Not yet a user-callable transaction:** the top-level Kotlin helper remains private/unused and no Flutter MethodChannel route invokes it. This was intentionally kept closed pending compilation and fault-injection verification.
- **iOS remains incomplete:** current `AppDelegate.swift` still has profile lock and durable journal methods plus file-level `renamex_np(RENAME_EXCL)`, but no whole-directory C/O/S inspection and transaction coordinator invocation.
- **Verification remains outstanding:** no Android NDK build, Kotlin compile, full native host suite, iOS build, or on-device interruption/fault-injection run has been completed for the adapter. GitHub check-runs for the latest source commit returned zero runs.
- **Release rule:** keep `atomicNoReplaceRename` false, keep `RestoreDestructiveExecutionGate.enabled` false, keep PR #1 draft/unmerged, and keep M211 blocked until Android and iOS parity, regression tests, release builds and device tests pass.

### BUG-050 follow-up: iOS transaction state machine added, Darwin filesystem adapter still missing (2026-12-16)

- Added the platform-neutral Swift C/O/S transaction coordinator to `ios/Runner/AppDelegate.swift` and registered a new Swift host test source in `tools/ios_journal_host_tests/run_host_tests.sh`.
- The coordinator now represents the same ordered journal/rename/sync/re-inspect/manual-review/lock-disposition rules as Android's shared C++ core. This is not yet a concrete iOS filesystem adapter.
- **Remaining iOS blocker:** no production Darwin `Operations` implementation yet binds Documents/private_receipts and Application Support/RestoreStaging through descriptor-relative no-follow inspection, recursive tree validation, same-filesystem identity checks, and `renameatx_np(RENAME_EXCL)` directory moves. The AppDelegate does not yet invoke this coordinator while retaining its held profile lock.
- **Verification:** the coordinator was compiled as a host Swift copy and seven focused scenarios passed. The full checked-in iOS host runner, iOS SDK build, Darwin filesystem adapter and device fault-injection were not run.
- **Status:** BUG-050 remains P0/OPEN; no iOS capability flags or restore gates are enabled.

### BUG-050 follow-up: iOS Darwin C/O/S source adapter integrated, runtime verification pending (2026-12-16)

- **iOS source changes now present:** `DarwinRestoreReceiptsDirectoryOperations` in `ios/Runner/AppDelegate.swift` opens fixed Documents/private_receipts and Application Support/RestoreStaging roots with no-follow directory descriptors, uses `openat`/`fstatat(AT_SYMLINK_NOFOLLOW)`, recursively checks each C/O/S tree, rejects symlink/special entries, compares device/inode identities and same-filesystem parent identities, and uses `renameatx_np(RENAME_EXCL)` for both directory moves followed by parent fsync and post-rename identity inspection.
- Added a private AppDelegate transaction wrapper that verifies the exact held profile-lock dictionary entry, holds the in-process ownership guard across the synchronous operation, validates the five journal states, and calls the existing durable journal appender with exact previous-snapshot values. It returns lock disposition and does not release the lock. No MethodChannel route exposes the operation.
- **Verification pending:** Darwin-specific AppDelegate/adapter has not been compiled with an iOS SDK, the checked-in full Swift host runner has not run, and no iOS device/simulator fault-injection has been performed. The prior seven-case Linux Swift host check covered only the platform-neutral coordinator, not this Darwin adapter.
- **Status:** BUG-050 remains P0/OPEN until iOS build/device tests and Android/iOS parity pass. Keep restore capability and destructive execution disabled.

### BUG-050 follow-up: repeat full iOS tree inspection immediately before rename (2026-12-16)

- Added a second recursive no-follow inspection of the exact source directory immediately before each `renameatx_np(RENAME_EXCL)` call. It must match the device/inode identity supplied by the shared coordinator; a final top-level identity check follows before rename.
- This protects against a directory's contents changing while retaining the same top-level inode between the coordinator's phase inspection and the rename boundary.
- **Verification:** source review only; iOS SDK build and filesystem fault-injection remain outstanding. BUG-050 remains P0/OPEN.
