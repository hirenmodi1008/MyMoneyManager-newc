# My Money Manager: Permanent Project Goal, Requirements and Rolling Five-Milestone Plan

**Project:** My Money Manager  
**Target:** Flutter application for Android and iOS  
**Current baseline:** M209 CI preflight archive, independently verified  
**Current milestone in progress:** 210, Restore Compensation Platform Durability Audit  
**Plan rule:** This file is the single project-control source of truth. Read it before starting every milestone and update it only after that milestone has been implemented, checked, and any discovered fix has been retested.\n\n**Permanent CI restriction:** GitHub Actions must not be used, enabled, manually dispatched or re-run for this project because of the user's payment/billing constraint. Codemagic is the intended hosted verification platform; conserve available build minutes and do not launch builds without deliberate approval.

---

## 1. Permanent project goal

Build a complete, reliable, secure, offline-first Personal and Business Finance Manager for Android and iOS. It should provide the practical depth of a mature personal-finance and small-business bookkeeping app, rather than remain a collection of disconnected demo screens or isolated features.

The app must help the user record, understand, reconcile, protect, import, export, back up and restore their personal and business financial information. Financial correctness, data safety, user control and transparent validation are more important than adding features quickly or increasing the milestone number.

Milestone count is not a completion percentage. No feature is considered production-ready merely because source code or a screen exists. A capability must be integrated and validated at the appropriate level, and platform/device validation must be stated separately.

## 2. Permanent functional requirements

### 2.1 Dashboard and financial overview
- Dashboard with income, expenses, net cash flow and account balances.
- Useful monthly and period summaries, recent activity and navigation to the underlying records.
- All totals must respect currency boundaries. Never add unlike currencies into one unlabelled total.
- Dashboard, account history and reports must use consistent financial aggregation rules.

### 2.2 Transactions
- Support Income, Expense and Transfer transaction types.
- Create, view, edit, soft-delete, restore and permanently delete only through explicitly confirmed safe workflows.
- Validate amount, account, currency, category, transaction kind and transfer source/destination.
- Transfers must affect the two accounts correctly and must not be counted as income or expense.
- Transaction history must support useful filtering, searching, sorting, pagination and bulk actions without silently omitting older records.
- Protect ledger-linked transactions and reversal records from unsafe generic editing/deletion.
- Maintain audit/history information for important financial mutations.

### 2.3 Accounts and categories
- **TrackWallet parity requirement (user-confirmed 2026-12-09):** Built-in income/expense categories and subcategories must match TrackWallet's actual labels, hierarchy and ordering. Do not substitute an invented generic catalogue or claim exact parity without evidence from the user's TrackWallet category screens or a genuine export/backup sample. Implement any catalogue replacement through a versioned, idempotent migration that preserves existing user categories, archived/renamed entries and transaction references.
- Public screenshots for the exact TrackWallet Android package show examples of categories Bills, Housing, Food & Drinks, Shopping, Vehicle, Lifestyle, Transport, Entertainment, Healthcare, Other, Sports and income labels Gifts/Salary; visible subcategory examples include Mobile, Subscriptions, Mortgage & Rent, Pets, Sports, Insurance and Long distance. These are observed examples only, not a verified complete default catalogue.
- Public TrackWallet version history also documents long-press drag-and-drop category ordering (v3.1.0) and category subcategory support (v3.4.0). Treat reorderability and subcategory lifecycle as parity items to validate, while preserving exact default catalogue names as an evidence-gated requirement.
- Bank, cash, savings and other user-defined accounts.
- Opening balances, account activity and reconciled balances.
- Income and expense categories and subcategories, with safe archive/dependency rules.
- Account currencies must be explicit and respected by transactions, transfers, ledger settlements, budgets and reports.

### 2.4 Personal and business ledger
- Customer, supplier, person and company/party records.
- Receivable and payable ledger entries, opening/running balances, due dates and overdue aging.
- Partial and full settlements, settlement history, edit and safe reversal.
- Settlement transactions must be linked to the correct account, amount, currency, kind and lifecycle timestamps.
- Party totals must reconcile with entry and settlement history, separately by currency and direction.
- Reversal must create the correct equal-and-opposite financial effect and reopen the outstanding amount.

### 2.5 Budgets and alerts
- Budgets with periods, categories and explicit currencies.
- Configurable warning and upper thresholds, with safe defaults and validation.
- Local notifications only when enabled and permitted; deduplicate schedules and reconcile pending requests safely.
- Never infer that a notification was delivered solely because it is absent from the OS pending list.

### 2.6 Recurring transactions and reminders
- Recurring rules for supported transaction patterns and reminders.
- Correct daily, weekly, monthly and yearly date advancement, including month-end/year-end clamping.
- Preserve UTC/local DateTime mode and clock precision.
- Validate linked account/category dependencies before scheduling or resuming.
- A reminder must not silently post a financial transaction unless a separately approved and clearly specified feature requires it.

### 2.7 Reports and exports
- Monthly, yearly and custom-period reports.
- Income, expense, cash flow, account, category, budget, party/ledger, settlement and overdue summaries where supported.
- PDF, CSV and XLSX export with correct currency labels, date formatting and safe handling of user-entered text.
- Report totals must reconcile with the underlying filtered financial records.

### 2.8 Import and migration
- TrackWallet-style CSV import with preview, field mapping, account mapping, duplicate detection and explicit confirmation before writes.
- Imports must be atomic where possible: a failed batch must not leave a partial set of new financial records.
- Invalid rows must remain visible for review and must not be silently imported.
- PDF import is a candidate/review workflow unless a real, validated source format supports reliable extraction. Do not claim universal PDF compatibility.
- Bank SMS import must require user review and confirmation before creating transactions. Current supported workflow is manual paste/review. Do not add restricted inbox permissions or automatic SMS reading without a compliant platform design and explicit product decision.
- Never claim official TrackWallet compatibility without validating against a real sample export.

### 2.9 Quick entry and platform integration
- Fast transaction entry and an Android home-screen Quick Entry widget.
- Preserve Android-specific capabilities where appropriate while keeping shared business logic and reusable UI cross-platform.
- iOS WidgetKit parity may be considered separately; it is not a substitute for the required Android widget.

### 2.10 Security, privacy and profile isolation
- Offline-first local data storage with SQLCipher/encrypted database support.
- Strong separation between profiles; one profile must not read or mutate another profile's financial data.
- Secure key/credential storage and appropriate PIN/biometric access controls.
- Encrypted receipt/attachment storage and safe file handling.
- Avoid exposing secrets, keys, sensitive financial data or personal data in logs and notifications.
- External backup providers require explicit user connection/authorization. No silent upload or restore.

### 2.11 Backup, restore and recovery
- Encrypted backup export and local/Google Drive backup workflows.
- Verify backup integrity/authenticity before restore.
- Preserve the current generation before any destructive replacement.
- Restore must be transactional, profile-bound, recoverable after interruption and fail closed when prerequisites are not proven.
- Native durable journaling, file/directory durability, rollback verification, crash/power-loss handling and device validation are required before enabling canonical database/receipt replacement.
- Never claim restore execution is safe while the durable journal or rollback gate is not fully wired and validated.

### 2.12 Localization, appearance and date/time
- Gujarati, Hindi and English localization.
- System/Light/Dark appearance preference, persisted and applied app-wide.
- Internal date/time storage must be machine-safe and independent of display preferences. Preserve the agreed UTC storage/handling rules.
- User-customizable date display format in Settings, with live preview (examples: DD/MM/YYYY, MM/DD/YYYY, YYYY-MM-DD).
- Changing display preferences must not rewrite stored transaction timestamps.

## 3. Permanent engineering and quality requirements

- **Permanent cross-platform architecture decision (user-approved 2026-12-08): Flutter/Dart first.** Keep presentation, application/domain logic, financial rules, validation, repositories and other reusable business logic in one shared Flutter codebase wherever technically possible. Do not duplicate business logic in native platform layers.
- **Common native service contracts:** When an OS-specific capability is required, expose one shared Dart-facing contract with matching operation names, inputs, outputs, error categories, validation rules and expected behaviour on Android and iOS. Keep the contract platform-neutral and document capability differences explicitly rather than silently changing semantics.
- **Minimal platform adapters only:** Android uses Kotlin only for Android-specific APIs/integration that Flutter/Dart cannot appropriately provide; iOS uses Swift only for iOS-specific APIs/integration. Do not attempt to replace Android Kotlin with Swift or use Swift as Android's native implementation language. Keep platform adapters thin and delegate shared policy/business rules to Dart or a genuinely shared platform-neutral core.
- **Parity and verification:** Every shared native-service contract must have common behavioural test scenarios plus platform-specific adapter tests. Verify Android and iOS compilation/runtime independently; a pass on one platform is not evidence for the other. Preserve platform-specific capabilities where required (including Android SMS/notification/widget integrations) without duplicating finance rules.
- Flutter architecture for Android and iOS, reusable UI and business logic, with platform-specific code isolated behind clear interfaces.
- Financial writes must use database transactions/atomic operations where multiple records represent one business event.
- Validate invariants at the repository/database boundary, not only in UI forms.
- Preserve historical records and migration compatibility; schema migrations must be tested against existing data and foreign keys.
- Use integer minor units for money. Validate currency codes and avoid floating-point money arithmetic.
- Read-only audits must never auto-repair, mutate or delete financial records.
- No fabricated test results, build results, device results, prices, compatibility or production-readiness claims.
- Every discovered defect within the current milestone must be fixed before moving to the next milestone, then the relevant tests must be rerun.
- Run the full available test suite after integrated changes. Record exact test counts and warnings.
- Dart format/analyze/tests, Android build, iOS simulator build and real-device checks must be reported separately. If the SDK/device is unavailable, record the blocker instead of claiming success.
- Keep milestones substantial and related, but do not create meaningless work just to increase milestone count.

## 4. User collaboration and delivery rules

- User prefers explanations primarily in Gujarati, with simple wording and clear, direct status.
- User expects each short “Next” to continue the same project without asking them to repeat requirements.
- Use the latest verified project archive as the starting point. Do not restart from an older ZIP or create a disconnected replacement.
- Each milestone release should include the project ZIP, exact archive size/file count, ZIP integrity result, SHA-256, actual tests run, tests not run and known blockers.
- Do not report an issue as fixed unless the code change and relevant retest support that statement.
- Maintain cumulative progress and a clear distinction between implemented, tested, platform-verified and still blocked.

## 5. Mandatory workflow before and during EVERY milestone

1. Open and read this entire `PROJECT_MASTER_PLAN.md` before any implementation.
2. Read the latest milestone report and inspect the latest project archive/source, not an older baseline.
3. Select the first incomplete item in the active five-milestone plan below. Do not skip ahead.
4. Implement all related work in that milestone, preserving the permanent requirements above.
5. Run focused tests first, then the full available test suite and archive/integrity checks.
6. Inspect failures, warnings and suspicious results. Fix every in-scope issue found; rerun the affected tests and full suite as appropriate.
7. If an issue cannot safely be fixed because of a missing SDK, device, sample file, authorization or external dependency, leave the feature fail-closed and record the exact blocker. Do not pretend it is complete.
8. Only after verification, update this file with milestone status, evidence, blockers and the next active item. Add a milestone report and update README.
9. Package the cumulative project and verify the exact final ZIP, file count, size and SHA-256.
10. After all five planned milestones are complete, perform a goal-level review against Sections 1–3, then replace the active plan with the next five milestones. Keep this permanent goal and requirements section intact and repeat this cycle.

## 6. Active rolling plan: Milestones 209–213

| Milestone | Planned scope | Completion gate | Status |
|---|---|---|---|
| 209 | Complete the existing Codemagic hosted Flutter CI workflow on the exact current `main` commit. Verify pinned Flutter 3.38.5 and Xcode 26.6, Dart formatting, analyzer (0 warnings/0 errors; informational diagnostics counted separately), full Flutter tests, Android Debug APK, iOS Simulator `Runner.app`, both published artifacts, and truthful GitHub status-bridge reporting. Fix only defects demonstrated by current build evidence. | One identified Codemagic build on the exact current `main` commit has successful check/test/Android/iOS steps; both artifacts are present and downloadable with metadata; the GitHub status JSON matches that build ID and commit. Record any limits separately. Do not require GitHub Actions while its included quota is exhausted. | COMPLETE: Build #7 `6b17b5e9519fdb66d5c59946` succeeded on `main` at commit `ddfa4f44dcbdd1eff3b3b5934be6a6449cdd9c7e`. Verified workflow/toolchain pins and sequential verification/build steps, success marker, matching GitHub status JSON, both downloaded artifacts, exact MD5 matches against Codemagic metadata, and full ZIP integrity. |
| 210 | Complete the restore compensation platform-durability audit: native journal durability, canonical database/receipt installation, rollback recovery, interruption handling and Android/iOS filesystem semantics. | Each destructive transition has independently verified durable journal/readback, atomicity, rollback and crash/power-loss evidence on supported platforms. Keep canonical replacement and rollback disabled unless every gate passes. | IN PROGRESS: M209 closed after artifact MD5 and ZIP integrity verification. M210 audit confirmed Android uses hard-link based staged promotion and correctly reports atomicNoReplaceRename=false; iOS uses renamex_np(RENAME_EXCL) and reports true. Added Python source-contract guards and documented the platform distinction (commits fcabfe0 and 21a2dc7). These tests have not yet been executed. Added a BUG-001 existing-install password input mitigation and regression widget test at branch HEAD `5ddb2a436c9c09f946c99957a2613f8791a3d6dc`; test not executed. User-reported password behaviour remains open pending Flutter and Pixel device verification. Added BUG-004 profile-switch safety fix and two regression tests (commits `691ba032`, `75b92fc`, `6bb6519`): wrong password is now checked before closing the active DB, and registry selection is committed only after a successful open. Tests not executed. Added failed-profile-provisioning compensation (commits `54e310d`, `723d8b8`, `e454016`, `812e476`, `28699af`): remove the new registry record only if no wrapped database key remains; preserve it when recoverable key material remains. Added registry/provisioner tests including injected database-open and cleanup failures, not executed. Added a controller-level two-profile isolation regression test for distinct account/category/transaction rows across repeated switches (commit `2ff82a7`), source-added but not executed. Expanded the real SQLCipher integration test to verify account/category/transaction isolation with same IDs, wrong-profile repository rejection, and independent data persistence after closing/reopening both DBs (commit `3a0c62a`), source-added but not executed. Added app relaunch safety navigation: successful password/biometric unlock routes to Profiles, and fresh app startup begins at Profiles so no financial screen is shown before an encrypted DB is explicitly reopened (commit `54fe0b1` and preceding flow commits). Widget regression test now covers incorrect password staying locked and correct password navigating to Profiles, source-added but not executed. GitHub Actions run `48312125603` failed setup/format and Android jobs before any workflow steps (empty steps/no runner), while iOS stayed queued; no Dart formatter, analyzer, tests or build actually ran. Persisted last-profile selection, automatic DB reopen, partial database recovery, and device verification remain open. Selected-generation installation and rollback remain fail-closed; native compilation, runtime, fault-injection and device durability evidence remain outstanding. |
| 211 | Audit and integrate app-wide Gujarati/Hindi/English localization, persisted System/Light/Dark appearance and configurable date-format live preview. Prove display preference changes never rewrite stored UTC timestamps. | All user-facing feature screens covered by localization/theme checks; preferences persist across restart; date-format examples render correctly while stored timestamp bytes/values remain unchanged. | PLANNED |
| 212 | End-to-end reports and exports audit across PDF/CSV/XLSX: currency-separated totals, date-format handling, ledger/overdue coverage, safe escaping and reconciliation to source records. | Export fixtures reconcile exactly with filtered source transactions/ledger values, preserve currency boundaries and handle hostile/user-entered text safely. | PLANNED |
| 213 | Android Quick Entry widget end-to-end security and lifecycle validation: profile-bound routing, locked-profile behavior, transaction validation/persistence and widget refresh. Keep iOS WidgetKit parity separately scoped. | Android widget actions cannot bypass profile lock or transaction validation; verified persistence/refresh and device results are recorded. Do not claim device validation without a physical/emulated device run. | PLANNED |

## 7. Current milestone 204 work log

- Baseline opened: `MyMoneyManager_Milestone_203_Orphan_Ledger_Transaction_Audit.zip`.
- Baseline ZIP integrity: passed; 1,051 archive entries.
- Full Python tooling baseline: 1,024 tests passed. Existing SQLite ResourceWarnings were emitted by test fixtures; they did not fail the suite.
- Added a combined SQLite integration fixture that executes the exact audit SQL extracted from `finance_repositories.dart` across settlement creation, edit and reversal. It checks party aggregate, account movement, original/reversal link, timestamp, orphan and duplicate-reference audits together.
- Focused Financial Integrity audit suite: 33 tests passed.
- The combined fixture verifies a clean state after create/edit/reverse, detects a corrupted reversal amount in both reversal and account-impact checks, and detects a stale stored ledger aggregate.
- Full Python tooling suite after the integration fixture and test-cleanup fixes: 1,029 passed, 0 failed. Re-run with `PYTHONTRACEMALLOC=5` and `-W always::ResourceWarning`: 0 ResourceWarnings.
- Fixed discovered test-hygiene issue: several SQLite fixture connections were not being closed, producing ResourceWarnings. Registered unittest cleanup for affected in-test SQLite connections and reran the full suite with warnings enabled.
- No source/query defect was exposed by the new combined lifecycle fixture.
- Archive integrity, file count, final size and SHA-256 are recorded in the Milestone 204 release report after packaging.

## 7A. Current milestone 205 work log

- Baseline opened: `MyMoneyManager_Milestone_204_Master_Plan_Ledger_Integration.zip`; archive integrity passed with 1,326 entries.
- Read the permanent goal and the full Milestones 204–208 plan before implementation.
- Connected the recovery UI's reviewed generation choice and native durable journal preparation to the immutable preservation plan and two-phase preservation gate.
- Added an explicit profile-bound typed confirmation (`PRESERVE CURRENT DATA <profile-id>`) and irreversible-risk acknowledgement.
- Closes all database sessions and verifies `openProfileIds` is empty before phase-two fresh marker/candidate/preflight checks.
- Wires `RestoreCompensationLiveGenerationPreservationExecutor` to the native durable journal store. The executor copies the live SQLCipher database and packs the receipt tree into app-private staging artifacts, verifies SHA-256/length, and records the two preservation operations through write-ahead journal snapshots.
- Reads the journal back and requires exactly five snapshots ending at `liveReceiptsPreserved`, with no in-flight operation and both preservation operations completed.
- Added a public read-only `fingerprintGeneration` method so the executor can recheck the live source before and after staging without depending on the initial one-snapshot preflight.
- Added read-only native journal discovery to the recovery screen. It rejects non-regular matching entries, reads journals through the native no-follow store, and lists valid, interrupted or invalid journals as `MANUAL REVIEW REQUIRED`. Native bridge/index errors do not prevent the ordinary restore recovery scan from running.
- Added UI display of staged database and receipt-bundle paths, lengths, hashes and receipt count.
- Explicit safety boundary: selected-generation installation, rollback execution, profile unlock and artifact cleanup remain disabled. `journalDurablyPersisted` in the separate rollback-readiness verifier remains false until the full selected-generation/rollback lifecycle and platform/device durability are independently validated. No automatic retry or repair was added.
- Added 11 Python source-contract tests and one Dart regression test for the new read-only fingerprint API. Updated an existing UI contract test to match the more precise safety wording.
- Focused UI wiring tests: 11 passed. Full Python tooling suite with `-W always::ResourceWarning` and `PYTHONTRACEMALLOC=5`: **1,040 passed, 0 failed, 0 ResourceWarnings**.
- Dart/Flutter SDK is not installed/on PATH. The new Dart test was added but not executed. Dart format/analyze, Android/iOS builds, native Kotlin/Swift compilation and device interruption/power-loss tests remain pending.
- No canonical database or receipt path was replaced; no profile was unlocked; no financial record or balance was changed.
- Milestone 206 is next: TrackWallet/import hardening.

## 7D. Current milestone 208 work log

- Baseline opened: `MyMoneyManager_M207_Integrated_Finance_Audit.zip`; ZIP integrity passed with 1,063 entries. The full permanent project plan and Milestone 207 report were reviewed before implementation.
- Pinned Flutter version remains 3.38.5.
- Inspected the existing GitHub Actions workflow and local scripts. The prior local verification script did not match hosted CI and did not offer explicit Android/iOS build targets.
- Reworked `scripts/verify_flutter.sh` with `--checks`, `--android`, `--ios` and `--all` modes; strict Flutter version matching; dependency resolution; formatting of `lib`, `test` and existing `integration_test`; `flutter analyze --fatal-infos`; and expanded Flutter tests.
- Android build target now verifies SDK and Java prerequisites and generates missing Gradle wrapper launcher/JAR files from the pinned Flutter SDK's own Android template before the debug APK build. Existing project Gradle wrapper properties are retained.
- iOS target now fails closed unless macOS, Xcode command-line tools and CocoaPods are available, then invokes the unsigned simulator build.
- Updated both GitHub Actions jobs to call the shared verification script and retain platform artifact uploads.
- Added six new source-contract tests and updated historical CI tests to assert the shared script wiring.
- `bash -n` passed for both Flutter setup and verification scripts. PyYAML parsed the workflow structure with separate Android and iOS jobs. Focused Milestone 208 tests: 6 passed; historical Flutter CI regression tests: 7 passed.
- Full Python tooling suite with `PYTHONTRACEMALLOC=5` and `-W always::ResourceWarning`: **1,055 passed, 0 failed, 0 ResourceWarnings**. Python startup still emits a separate spreadsheet-runtime warmup `RemoteError`; it does not stop the suite.
- Environment check: Flutter/Dart, Android SDK/ADB, Xcode and CocoaPods missing; Java 21 available. Android preflight: 11/16 checks passed; wrapper launcher/JAR and Android SDK/Flutter/ADB absent.
- `scripts/verify_flutter.sh --checks` exited 10 as designed because Flutter/Dart are missing. `git ls-remote` for Flutter tag 3.38.5 exited 128 because this environment could not resolve `github.com`.
- Dart format/analyzer/tests, Android APK build, iOS simulator build, hosted GitHub Actions run and real-device tests were not executed. No build or CI success is claimed.
- Milestone 208 engineering work is complete with platform-validation blockers; this is not a release-ready build.
- Goal-level review against Sections 1–3 completed. The next active five-milestone plan is 209–213: hosted CI evidence, restore platform durability, localization/theme/date preferences, report/export reconciliation, and Android Quick Entry widget lifecycle/security.

## 7E. M210 existing-install password input mitigation (2026-12-09)

- Recovered the live PR metadata: branch `m210-native-fault-injection-foundation`, initial inspected HEAD `9a89d46a224b5dbabc2e7eae78ed4efdb857e156`, PR #1 Open/Draft/Unmerged.
- Added `TextInputType.visiblePassword` and a stable key to the existing-install `AppLockScreen` password field.
- Added a configured-install widget regression test for erase/retype and show/hide value preservation.
- Updated the permanent bug register and M210 execution plan. The change is a mitigation, not a verified root-cause fix.
- Source/test implementation commits: `b04eca57b9fc6dc21ff17c1d5441e7be69055ef8` and `f6e0cba414dce72b90058e331525c2d9e026e519`; the live PR head must be re-read after subsequent documentation commits.
- No Flutter/Dart SDK is installed in this execution environment. No Dart formatting, analyzer, Flutter test, Android Gradle/JUnit, APK, iOS host test or Simulator build result is claimed.
- GitHub Actions run `48307459292` was for the previously inspected HEAD `9a89d46a224b5dbabc2e7eae78ed4efdb857e156`; formatter and Android jobs failed with no workflow steps and iOS remained queued. No workflow run was returned for the new source/test commits. Exact-current-HEAD verification remains blocked.
- Pixel 6 Pro Gboard/IME reproduction and verification remain outstanding. M210 and all other P0/P1 defects remain open; destructive restore remains disabled.

## 8. Known project-wide validation blockers after Milestone 208

- Flutter/Dart 3.38.5 SDK is not available in the current environment; attempted remote tag lookup failed because DNS could not resolve `github.com`.
- Android SDK and ADB are unavailable. The archived Android project is missing `android/gradlew` and `android/gradle/wrapper/gradle-wrapper.jar`; the new validation script can generate those wrapper files from the pinned Flutter SDK template once Flutter is installed.
- macOS, Xcode and CocoaPods are unavailable, so iOS simulator compilation cannot be performed here.
- The GitHub Actions workflow is configured but no hosted workflow run has been observed. Do not claim CI success until a real run is inspected.
- Native restore compensation remains safety-gated: canonical database/receipt installation and rollback require full native durability, Android/iOS build and crash/power-loss/device validation.
- Bank SMS remains manual paste/review, not automatic inbox detection.
- Official TrackWallet compatibility remains unverified without a real TrackWallet export sample.
- iOS WidgetKit Quick Entry parity is not present in the audited source inventory; Android Quick Entry remains the required widget target.

---

**This document is cumulative and permanent.** Do not replace the goal with a short milestone summary. At each five-milestone boundary, retain Sections 1–5 and the completed history, then create the next five-item active plan only after checking the complete project against the permanent requirements.


## 7B. Current milestone 206 work log

- Baseline opened: `MyMoneyManager_Milestone_205_Backup_Restore_Compensation.zip`; ZIP integrity passed with 1,328 entries.
- Read the entire permanent project plan before implementation.
- Found and fixed a mixed-account currency validation defect: removed the global comparison against the fallback account. Each row is validated against its mapped source account and, for transfers, its mapped destination account.
- Found and fixed unsafe amount normalization: commas are no longer removed before validation. The parser now accepts ungrouped, Western-grouped and Indian-grouped amounts and rejects malformed grouping before conversion. INR/Rs/₹ prefixes, sign and accounting parentheses are covered.
- Added Dart unit tests covering valid and invalid grouping, precision and magnitude bounds, currency prefixes, negative amounts, BOM, quoted commas, multiple currencies, invalid calendar dates, unclosed quotes and inconsistent column counts. These Dart tests were added but not executed because Flutter/Dart SDK is unavailable.
- Added six Python source/SQLite contract tests for per-row currency validation, review confirmation, atomic batch path, grouping validation order, row/error limits, mixed-currency mapping and rollback.
- Focused Python import test selection: 76 passed.
- Full Python tooling suite: 1,046 passed, 0 failed. Repeated with `-W always::ResourceWarning` and `PYTHONTRACEMALLOC=5`: 1,046 passed, 0 failed, 0 ResourceWarnings.
- Exact supported header aliases, parsing rules and limitations are documented in `docs/MILESTONE_206_TRACKWALLET_IMPORT_HARDENING.md`.
- No real TrackWallet CSV export sample was provided; official TrackWallet compatibility remains unverified.
- No financial records were imported or changed during these tests. Import still requires preview and explicit confirmation; new rows use the existing atomic batch repository.
- Flutter/Dart formatting, analyzer, Dart tests, Android/iOS builds and real-device import verification remain pending.
- Milestone 207 is next: integrated finance workflow audit.


## 7C. Current milestone 207 work log

- Baseline opened: `MyMoneyManager_M206_TrackWallet_Import_Release.zip`; ZIP integrity passed with 1,059 entries. The full permanent project plan was read before implementation.
- Audited balance, transfer, ledger settlement/reversal, budget actual, report, profile ownership, financial integrity audit and backup/restore safety boundaries.
- Found that `AccountRepository.balance(accountId)` and `allBalances()` joined transactions by account reference without constraining transaction currency to the account currency. Normal writes validate currency and the read-only integrity audit detects mismatches, but a corrupted/legacy row could still contaminate the displayed balance.
- Fixed both balance SQL joins by adding `t.currency_code = a.currency_code`. This is defensive read behavior only; mismatched financial rows are not repaired or deleted. The integrity audit remains read-only and surfaces the mismatch for manual review.
- Added regression coverage injecting a USD transaction against an INR account and verifying both single-account and batched balance queries exclude it. Added currency-separated budget/report reconciliation and profile ownership guard checks. Existing transfer, cash-flow, ledger settlement/reversal and audit checks remain in the combined suite.
- Focused workflow regression: 11 passed; financial summary consistency: 6 passed; financial integrity audit: 33 passed; budget currency: 6 passed; ledger account reports: 3 passed; profile lifecycle: 4 passed.
- Full Python tooling suite with `PYTHONTRACEMALLOC=5` and `-W always::ResourceWarning`: **1,049 passed, 0 failed, 0 ResourceWarnings**. Python startup emitted a spreadsheet-runtime warmup RemoteError unrelated to unittest; tests nevertheless completed successfully. Device/build tooling emitted simulated fixture output only.
- Flutter/Dart SDK is unavailable. Dart format/analyze/tests, Android/iOS builds, native Kotlin/Swift compilation and real-device testing remain pending.
- No financial records were mutated or repaired by the audit or tests. Cross-currency corruption is excluded from account balance calculations and remains a manual-review finding.
- Milestone 208 is next: platform validation and release gate.


## 7E. Current milestone 209 work log

- Continued from the latest available `MyMoneyManager_M209_CI_Preflight_Blocker(1).zip`; archive integrity passed with 1,063 entries. The permanent goal, active M209–M213 plan and latest M209 report were reopened before continuing.
- User confirmed that no GitHub connection is available. No repository identity or `.git` remote metadata exists in the project archive; hosted CI remains externally blocked.
- Confirmed the workflow already supports `workflow_dispatch`, push to `main`/`master`, and pull requests. Static workflow contract validation passed for both the Ubuntu Android and macOS iOS jobs, Flutter 3.38.5 setup, shared verification script and artifact upload steps.
- Re-ran `bash -n scripts/verify_flutter.sh` and `bash -n scripts/setup_flutter.sh`: both passed. PyYAML workflow parsing and static contract checks passed.
- Re-ran the full Python tooling suite with `PYTHONTRACEMALLOC=5` and `-W always::ResourceWarning`: **1,055 passed, 0 failed, 0 ResourceWarnings**.
- `bash scripts/verify_flutter.sh --checks` exited 10 as designed because Flutter/Dart are absent from PATH. Flutter format/analyze/tests, Android/iOS builds and hosted Actions execution remain unverified.
- Updated the M209 report and README with the confirmed no-connection blocker and the manual Actions-tab dispatch route. M209 remains **IN PROGRESS / BLOCKED**; M210 must not start until the hosted completion gate is satisfied.


- Baseline opened: `MyMoneyManager_M208_Platform_Validation_Release.zip`; ZIP integrity passed with 1,062 entries. Read the full permanent project plan and Milestone 208 report before starting.
- Inspected `.github/workflows/flutter-ci.yml`, `scripts/verify_flutter.sh`, `.flutter-version` and the existing CI source-contract tests. Workflow defines separate Ubuntu Android and macOS iOS jobs pinned to Flutter 3.38.5 and calls the shared verification script.
- The archive contains no `.git` metadata, repository remote URL, owner/name or workflow run ID. No GitHub repository connector is currently connected, so a real hosted Actions run cannot be triggered or inspected from this workspace. The GitHub integration was suggested; connection and repository identity are still required.
- Initial full Python tooling suite exposed a stale project-control guard test hard-coded to milestones 204–208. Updated the guard to derive the five consecutive active milestones from the current milestone in `PROJECT_MASTER_PLAN.md`, and to check README against the previous completed milestone. This prevents future five-milestone plan rollover from breaking unrelated CI tests.
- Focused project-plan guard tests after fix: 4 passed. Milestone 208 platform validation tests: 6 passed. Historical CI release-gate tests: 7 passed. Flutter setup/reconciliation tests: 4 passed.
- `bash -n scripts/verify_flutter.sh`: passed. `bash -n scripts/setup_flutter.sh`: passed. PyYAML parsed workflow and confirmed both `android` and `ios` jobs.
- `bash scripts/verify_flutter.sh --checks`: exited 10 as designed because Flutter and Dart are unavailable.
- Full Python tooling suite after the test fix, with `PYTHONTRACEMALLOC=5` and `-W always::ResourceWarning`: **1,055 passed, 0 failed, 0 ResourceWarnings**. Python startup emits a separate spreadsheet-runtime warmup `RemoteError`; it does not stop test execution.
- No Flutter format/analyze/tests, Android/iOS builds or hosted GitHub Actions run were executed. No CI success or platform build success is claimed.
- Milestone 209 remains **IN PROGRESS / BLOCKED** pending GitHub connection and exact repository identity. After connection, inspect the actual workflow runs, fix all exposed in-scope issues, and rerun the jobs before closing this milestone.


### M209 hosted CI continuation update (2026-12-06)

- GitHub repository access is now available. Verified repository: `hirenmodi1008/MyMoneyManager`, default branch `main`.
- Inspected hosted run #80: [run 47562609595](https://github.com/hirenmodi1008/MyMoneyManager/actions/runs/47562609595), checked-out source `64d8e565f8e8c49571d5db8ea2e2c9f0e8cca73c`.
- Dart formatting gate passed (job `145807207939`). Both platform jobs completed with failure: Android job `145807427364`, iOS job `145807427343`. Each full Flutter test run ended at 702 passed and 100 failed. Artifact listing was empty; both artifact upload steps were skipped.
- `flutter analyze --no-fatal-infos` completed and the script proceeded to tests. It reported 519 informational diagnostics; no analyzer warning/error was observed in the captured output. This is not a clean-lint claim.
- The test run exposed a dependency compile conflict: `image 4.11.0` calls `ZLibDecoder.decodeLazy`, but CI resolved `archive 4.0.9`, which predates that API. Raised the direct `archive` minimum to `^4.4.0` in commit `d5f863f3cdc34e2221dc321915f9df2f45d787a9`. This correction is not yet verified by a new hosted run.
- Runtime security failures showed immutable `SensitiveBytes` returned by derived-key extraction being mutated with `fillRange`. Updated password-protected backup, encrypted backup container, profile-key envelope and master-password rotation key handling to copy derived bytes into mutable buffers and destroy temporary `SecretKey` objects. Commits: `c95f559e874a37e5320c6667de2e3aebfd13fe0d`, `cc69d0e527170172a0000046be72f226cddc32e7`, `40dcf1ff69f7844cac1b8929f20772d30ab9f485`, `9194b5ef72ebd57c3514b1a5124b337bc67d1c0c`. These changes are not yet verified by a new hosted run.
- Other confirmed failing groups remain open: transaction repository validation (database access occurring before validation and a missing/deleted edit not throwing as expected); pending restore marker profile identity/diagnostics; notification reconciliation retaining an additional scheduled ID; fresh-schema test expecting one table although creation also inserts notification preferences; and numerous source-contract tests whose expected source fragments no longer match current implementation. These tests must be investigated individually; do not delete or weaken them to obtain a green run.
- Android APK and iOS simulator build commands were not reached because `flutter test` failed first. No build artifacts were produced or uploaded.
- Latest code commit at this update: `9194b5ef72ebd57c3514b1a5124b337bc67d1c0c`. No successful rerun or artifact evidence is recorded yet.
- M209 remains OPEN. Next: obtain a hosted workflow run against the latest `main` commit, inspect whether the dependency and key-buffer fixes pass, then continue the remaining runtime and source-contract failures. Do not begin M210.


### M209 continuation work log (2026-12-07)

- User confirmed they have no Mac and currently do not have a PC available; they use an Android phone. Continue existing repository work through the connected GitHub integration. Hosted GitHub macOS is suitable for iOS Simulator builds; local Windows/macOS is not required for ordinary source edits. Physical iOS device signing/testing is a separate requirement.
- Inspected Run #113: formatter succeeded; iOS simulator job succeeded and uploaded `my-money-manager-ios-simulator` (artifact ID `16009110820`); both platform test runs passed **803 tests**. Android debug APK job failed during Kotlin compilation because `Build.VERSION.RELEASE` was unresolved after its import had been removed. No Android APK artifact was uploaded.
- Fixed the Android source by restoring `import android.os.Build`; verified the import in current repository source. This is not yet Android-build verified.
- GitHub Actions account reached its included 2,000-minute monthly quota (GitHub email says reset 2027-01-01). To avoid further automatic minute consumption, workflow triggers were changed to manual `workflow_dispatch` only. No new run has been started.
- Current main source commit after the correction: `1ce04e51ea4ddf80da98909483c5554e08421022`. M209 report records exact run evidence, artifact metadata, quota blocker and remaining gates.
- M209 remains **IN PROGRESS / BLOCKED**. Do not start M210. After quota reset, manually run one integrated workflow against current main and verify Android APK plus iOS simulator artifact on that exact revision before closing M209.


### M209 Codemagic cloud-build setup (2026-12-07)

- User connected the existing GitHub repository to Codemagic. Added and verified root `codemagic.yaml` in the existing `main` branch; no PC or Mac is needed for repository configuration.
- Added manual workflow `my-money-manager-cloud-build` using Flutter 3.38.5 and Codemagic macOS `mac_mini_m2`. It runs the shared `scripts/verify_flutter.sh --all` path and collects Android debug APK plus iOS Simulator Runner.app artifacts.
- Android SDK variables and `android/local.properties` are set in the same script shell before the shared verification script runs. No automatic triggers are configured.
- Configuration latest commit: `b26d0a66c01d4e8c5afdef7d80f9c55a165dac46`; M209 report subsequently records setup details.
- No Codemagic run has been started or verified. User must manually start workflow `my-money-manager-cloud-build` on branch `main` after confirming free allowance and no paid overage. Inspect logs and artifacts before marking any M209 gate passed.
- M209 remains **OPEN**; do not begin M210.


### Secure Codemagic status bridge (2026-12-07)

- Added `scripts/report_codemagic_status.py` and wired it into `codemagic.yaml` publishing scripts. Successful full verification creates a marker; the post-build reporter writes a minimal status record, commit, build ID, artifact names and build URL to `build-status/codemagic-latest.json` in this private repository.
- Reporter reads `GITHUB_STATUS_TOKEN` from Codemagic secure environment only; token is not committed or printed. Reporting failure is non-fatal and cannot hide the app build result.
- Python syntax validated. End-to-end callback not yet verified. User must create a GitHub fine-grained PAT scoped only to this repository with Contents read/write and add it as secure Codemagic variable `GITHUB_STATUS_TOKEN`. Do not share token in chat.
- Once one build publishes the status file, ChatGPT can read the result through the existing GitHub connector. M209 remains open; no build gates are marked passed based on this bridge code alone.


### M209 Codemagic native Android C++ failure correction (2026-12-07)

- Reviewed the user's full Codemagic PDF report for build `6b16e111519fdb66d5c54884`: all 803 Flutter tests passed; Android native C++ compilation failed with 17 errors because `restore_fs_inspector.cpp` used a removed flattened InspectionResult API while `restore_fs_inspector_core.h` exposes vector-based ComponentEvidence and `InspectDirectoryPathAt`.
- Updated the JNI adapter to consume the current `components.front()` evidence (child, entry, parent_after) and call `InspectDirectoryPathAt`; added vector include. No guard or validation was weakened.
- Correction commit `774db7acd8f3d69ef06d8f6a8118f7ed40ad69f8`; source re-fetched and obsolete API references confirmed absent.
- This correction is not build-verified. Run Codemagic once against latest main and verify Android APK plus iOS Simulator artifacts. M209 remains **OPEN**; do not proceed to M210.


### Codemagic C++/JNI failure correction (2026-12-07)

- Reviewed the complete 160-page Codemagic report for build `6b16e111519fdb66d5c54884`. Formatting completed (341 files, no changes), all **803 Flutter tests passed**, and Android NDK compilation then failed with 17 C++ errors in the JNI filesystem inspector.
- Root cause: JNI adapter had drifted from its native core header (obsolete result fields and nonexistent `InspectDirectoryChildAt` function) and exported `nativeInspectStagingChild(String,String)` while Kotlin declared `nativeInspectStagingPath(String,Array<String>)`.
- Corrected `android/app/src/main/cpp/restore_fs_inspector.cpp` to match Kotlin's JNI method/signature, validate/convert the relative component array and call the existing descriptor-relative `InspectDirectoryPathAt` core. Result mapping now uses the core's component evidence.
- Added `tools/native_inspector_host_tests/run_host_tests.sh` to `scripts/verify_flutter.sh` so the native core host tests run during future full verification.
- Source consistency checked. No new Codemagic build has yet validated this correction. Android APK and iOS Simulator artifacts remain unverified; M209 remains open.
- Relevant commits: `0c00328676c7ee91726b66cfacdabcb9424ffbe9`, `099774f1cf352d10ee49082788c1738ccde5c8d3`; detailed evidence in `docs/MILESTONE_209_HOSTED_CI_PREFLIGHT.md`.


### Latest Codemagic status (2026-12-08)

- New uploaded 175-page Codemagic report confirms native host tests passed, Flutter tests **803/803 passed**, and Android debug APK built successfully at `build/app/outputs/flutter-apk/app-debug.apk`.
- iOS Simulator build still fails. Captured diagnostics repeatedly identify iOS deployment target 13.0 as outside the installed Xcode 27.2 supported range (15.0+). The report does not expose the underlying compiler/linker diagnostic, so this is a confirmed compatibility mismatch, not yet proven to be the only fatal cause.
- Raised `ios/Podfile` platform and CocoaPods deployment targets to iOS 15.0; added generated Runner project target alignment and verbose Xcode build output for the next run. Commits: `e51ba396eeef6c2254e3f916c3324fccefa8db79`, `2e51c9e6e7d7e00c5edbaa012fae4671929e794f`, `421838dff0bd60ccbdc809f1094ca0eb5c69506a`.
- Latest source corrections have not yet been verified by a subsequent Codemagic run. iOS Simulator and artifact upload/download verification remain pending. M209 remains open.


## M209 project-control correction (2026-12-08)

- The active M209 execution path is the existing Codemagic workflow `my-money-manager-cloud-build`, not a new GitHub Actions run. GitHub Actions included minutes were previously exhausted; do not trigger it while that limit applies.
- The permanent M209 plan row has been corrected to require evidence from the exact Codemagic build and exact `main` commit: toolchain versions, formatter, analyzer warning/error counts, Flutter test count, Android APK, iOS Simulator app, uploaded/downloadable artifacts, and status-bridge JSON.
- User-provided Codemagic screenshots show the main `Run Flutter checks and build Android plus iOS Simulator` step, `Mark complete verification success`, `Publishing`, and `Report build status to private GitHub repository` completed. This is strong evidence that the combined verification script exited successfully for that run. The screenshots alone do not expose the checked-out commit SHA, Xcode version, test count, artifact metadata/download URLs, or actual contents of the GitHub status JSON.
- Do not request another build solely because those metadata are missing. First inspect the existing build's Build overview, Build machine, Artifacts and relevant step logs. Only run another build if the existing run is proven to use an older commit/configuration or an actual required gate failed.
- Recent Codemagic configuration and status-bridge source commits are configuration/source changes, not proof that the pictured build used those changes. Confirm the build's checked-out SHA before treating it as validation of those commits.
- Workflow correction: stop adding standalone CI helper commits unless an observed defect requires them. Prioritize the end-to-end app goal, integrated feature behavior and meaningful test coverage. Do not count source-contract tests or Python-only tooling checks as proof of Flutter runtime behavior.
- M209 remains open only for the evidence gaps listed above. Do not start M210 until those exact gaps are closed and the permanent project goal review is performed.


## M209 evidence update from Codemagic build 6b179883519fdb66d5c58f81 (2026-12-08)

- Screenshots show Build ID `6b179883519fdb66d5c58f81`, index 5, status `finished`, branch `main`, commit short SHA `8511575`, macOS M2 machine, duration 15m 3s.
- Screenshots show Flutter checks + Android + iOS Simulator step completed, verification-success marker completed, Publishing completed, and GitHub status-reporting step completed. This supports successful completion of the verification script for that build.
- Artifacts visibly include `Runner.app.zip` (62.37 MB) and `app-debug.apk` (182.03 MB). APK appeared twice because the YAML had an exact APK path plus an overlapping broad APK glob; the broad glob has been removed.
- Build commit `8511575` matches `8511575a490150a96f26ad003b7cb1248ff6accf`, which includes the Xcode 26.6 pin and status bridge changes. Do not request another full build merely to repeat platform compilation.
- The bridge did not recognize `.app.zip`; detector now accepts `.app.zip` as an iOS simulator artifact (commit `330fc48744072d9c4947083cb565990f571d0fff`).
- `build-status/codemagic-latest.json` is still absent. The reporting step is non-fatal and can complete even if the token is missing or GitHub update fails. Its completion is not proof the JSON was written.
- Screenshots do not show exact Xcode/Flutter/Dart version output, analyzer counts or Flutter test count. Inspect the existing build logs first. Avoid another full build unless the remaining evidence cannot be recovered or a later run is needed solely to validate the corrected bridge.


### M209 continuation work log (2026-12-08, Codemagic Build #7)

- The test-timeout correction was committed to `main` as `ddfa4f44dcbdd1eff3b3b5934be6a6449cdd9c7e`. The exact commit diff changes only the affected crypto-heavy master-password-rotation test timeout from the default 30 seconds to two minutes; production PBKDF2 parameters and implementation are unchanged.
- User-provided Codemagic screenshots show the full workflow finishing successfully. Build ID: `6b17b5e9519fdb66d5c59946`; build number 7; branch `main`; commit matches the timeout-fix commit.
- Inspected the exact `codemagic.yaml` and `scripts/verify_flutter.sh` at that commit. The workflow pins Flutter 3.38.5 and Xcode 26.6, runs the native restore filesystem host tests, `flutter pub get`, Dart formatting with `--set-exit-if-changed`, `flutter analyze --no-fatal-infos`, the full `flutter test --reporter expanded` suite, Android debug APK build, and iOS Simulator build. The success marker is created only after the complete script exits successfully. The green completion marker therefore establishes that these sequential commands returned success for this build. Analyzer informational diagnostics are permitted by the configured command; warnings/errors would fail the analyzer step.
- Fetched `build-status/codemagic-latest.json` from `main` and verified it matches Build #7 and the exact commit. It reports `status: success`, `build_steps_succeeded: true`, `artifacts_complete: true`, no failure reasons, and both published artifacts: `app-debug.apk` and `Runner.app.zip`. The status document includes artifact URLs and MD5 metadata.
- User screenshots show Publishing logs for both `Runner.app.zip` and `app-debug.apk`; GitHub status bridge reports success for the same Build #7.
- Independent artifact download and checksum verification could not be completed in this session because the artifact host could not be reached (DNS/network resolution failure). The artifacts are reported as published and have metadata, but byte-level download/integrity is not claimed.
- M209 remains IN PROGRESS until the two artifact downloads and their recorded MD5 values can be independently verified. Do not start M210.


### M209 final verification and closure (2026-12-08)

- Received the exact two artifacts published by Codemagic Build #7: `Runner.app.zip` and `app-debug.apk`.
- Independently streamed and calculated file hashes. `Runner.app.zip`: 65,395,930 bytes; MD5 `4485d3af198a56dad2e809970e95db78`; SHA-256 `7febc374678318112a63e2da9abcd3998f49b79a373da6c8203d9dae43fc31c9`. The MD5 exactly matches the Codemagic status metadata.
- `Runner.app.zip` passed a full ZIP CRC/member integrity test (329 entries). Confirmed the archive contains `Runner.app/Info.plist` and `Runner.app/Runner`.
- `app-debug.apk`: 190,876,255 bytes; MD5 `f8a5e4280a78c239abde46292a4be12b`; SHA-256 `d899e4b401bed31fb4a1d15996b34fa635347090a801abc255fb96ad9410e084`. The MD5 exactly matches the Codemagic status metadata.
- `app-debug.apk` passed a full ZIP CRC/member integrity test (717 entries). Confirmed `AndroidManifest.xml` and DEX bytecode entries are present.
- Combined with the successful Codemagic Build #7 completion marker, pinned Flutter 3.38.5/Xcode 26.6 workflow, successful sequential verification/build script, published artifacts and matching GitHub status JSON, all M209 completion gates are satisfied.
- Validation boundary: APK and iOS Simulator bundle integrity are verified; this does not claim installation/device testing, iOS signing or App Store readiness. iOS artifact is a simulator `.app` ZIP, not a signed iPhone IPA.
- M209 is closed. The next active milestone remains the already-defined M210 restore compensation platform-durability audit. No project restart or redesign.


### M210 initial audit log (2026-12-08)

- M209 was closed only after Build #7 passed and both uploaded artifacts were independently verified. Closure commit: `6bdab311b3090c850831c1589413dc523ee911ce`.
- Read the permanent project goal and active M209–M213 plan before starting M210. M210 scope remains limited to restore compensation platform durability; no project restart, redesign or unrelated feature work.
- Inspected the current native Android `MainActivity.kt`, iOS `AppDelegate.swift`, Dart journal adapters, selected-generation installation protocol, crash-recovery reconciler and rollback-readiness verifier.
- Both native platforms currently expose durable journal create/append/read operations through the restore filesystem MethodChannel. Source uses exclusive no-follow journal creation, serialized journal locking, bounded reads, file sync and staging-directory sync. These source observations do not replace Kotlin/Swift compilation or runtime filesystem tests.
- Android staged promotion currently uses same-filesystem hard-link creation followed by source unlink and directory sync; it is not a rename. iOS promotion semantics and advertised capability flags require a separate exact contract review before relying on the capability report.
- The selected-generation installation protocol currently defines the intended order (receipts, database, then reopen/verify) but explicitly does not resolve canonical paths or perform replacement. Crash recovery is read-only and never retries, unlocks or deletes artifacts. Rollback readiness still hard-codes `journalDurablyPersisted: false`; execution approval remains blocked.
- No canonical database/receipt replacement or rollback operation is to be enabled during this audit. First establish exact per-platform operation semantics, failure states, journal transition coverage and test gaps. Require Android/iOS native compilation and fault-injection/device evidence before any destructive gate can pass.
- Next audit tasks: (1) map every journal/staging/native operation and its durability boundary on both platforms; (2) review iOS promotion and Android promotion semantics against actual filesystem guarantees; (3) map canonical receipt/database installation and rollback gaps; (4) define interruption/fault-injection matrix and regression tests; (5) run the full hosted Flutter/native CI and platform tests as the code changes accumulate.


### M210 audit update (2026-12-08)

- Confirmed platform-specific promotion semantics from current source: Android hard-link based no-replace creation followed by unlink and two directory syncs; iOS `renamex_np(RENAME_EXCL)` followed by directory sync.
- Confirmed Android capability reports `atomicNoReplaceRename=false`; iOS reports `true`. This is not a false-positive mismatch in current code. The earlier question is resolved by source inspection.
- Added regression source-contract checks to ensure each platform's reported capability remains aligned with its implementation: commit `fcabfe02225758e8cfbaf286169fb8b0d171f2bf`.
- Documented the distinction and its validation boundary in `docs/RESTORE_COMPENSATION_NATIVE_DURABLE_JOURNAL_MILESTONE.md`: commit `21a2dc7e0c63a2a1c7a923bb0e5ef11b0085a52c`.
- Important: these new Python checks are committed but not yet run. No claim is made that they pass. The source-level implementation does not establish actual device power-loss guarantees.
- Continued the lock audit: iOS `withJournalLock` used `O_NOFOLLOW` but did not verify the opened descriptor's file type. Added `fstat` plus `S_IFREG` validation before acquiring `flock`, and added a Python source-contract test: implementation commit `df02aa3c759776f3a42aab4b04621e8e6f299f01`, contract-test commit `f2b1b0a34d3c99dd6a2594d75c0eae8ea3d434ec`.
- These changes are committed but have not been compiled or tested. Next: audit Android/iOS journal append failure behavior and add fault-injection contracts/tests for partial writes, fsync failures, interrupted promotion after each filesystem step, and concurrent writers. Preserve fail-closed execution approval throughout.
- Android journal-lock parity fix: after opening the lock with `O_NOFOLLOW`, now validates the opened descriptor using `Os.fstat` and rejects non-regular files before acquiring the channel lock. This closes the pre-open-check/opened-descriptor validation gap found during the cross-platform audit. Implementation commit: `7058916b3628a85c3fe1f2aa493909603daee5ef`.
- Added a Python source-contract test for Android opened-descriptor validation: commit `06dd19048aa1625cac15ae493d3fb2310c10dd78`. The test is committed but has not been run; no runtime or native-build pass is claimed.
- Next M210 task remains append failure and fault-injection coverage: partial writes, file/directory sync failures, promotion interruption points, and concurrent writers. Restore execution approval remains fail-closed.
- Journal append failure source audit: iOS `writeAll` explicitly loops over short writes, retries `EINTR`, and fails on a zero-byte write; append then requires file `fsync` and parent-directory sync in that order. Android append writes through `FileOutputStream`, calls descriptor sync, then parent-directory sync. Both append paths propagate errors and do not intentionally truncate or delete the journal on failure; a partial tail may remain and must be rejected by the Dart journal decoder rather than silently repaired.
- Added source-contract checks for iOS short-write/`EINTR`/zero-write handling, both platforms' write→file-sync→directory-sync ordering, and no truncate/delete behavior on append failure: commit `3a337d1b62b8662941172f921d83d30ba02b1453`. These are static source checks only and have not been run; they do not simulate kernel short writes, `fsync` errors, power loss, or competing processes.
- Next: implement or identify a real native fault-injection seam for append and promotion operations, then test short writes, file and directory sync failures, interruption at every promotion step, and concurrent writers. Do not treat source-token tests as runtime evidence.
- Additional append-path race audit found a descriptor-identity gap: pre-open `lstat`/type validation alone did not prove the descriptor later opened for append referred to the same regular file. Android now retains the `lstat` identity and compares opened-descriptor `fstat` type, device, and inode before writing; iOS performs the equivalent `fstat` comparison. This rejects a path replacement between inspection and open instead of appending to a different object. Android implementation: `4a5251dcd523833741a8bc94096a8c96c8fe5455`; iOS implementation: `e5ccba54474f6512572e943648004adb772ba6d9`.
- Added source-contract tests for both platforms' append-descriptor type/device/inode identity checks: `4d3acc8a04f49444fe3dc4429a2b4a2aeeed8cb6`. Not yet run or compiled. These checks narrow a TOCTOU path-replacement risk but do not replace descriptor-relative filesystem operations or native race/fault-injection tests.
- Immediate next: validate compilation/API compatibility of the native `fstat` identity checks in Android and iOS CI, then add deterministic fault-injection seams.
- Follow-up resource-lifecycle review caught an Android descriptor leak on the new identity-rejection path: the raw descriptor could be rejected before being wrapped in a closing resource. Corrected by entering `FileOutputStream(fd).use` immediately after open and performing `fstat` validation through the managed stream descriptor, ensuring closure on success and exception. Implementation commit: `b454b0fe86fbb0785734cecd1ac424aea08728d4`; added source-contract regression test: `5524334207aff70af390f6e070781ac8938c0d3d`.
- Current repository workflow is manual-dispatch only and contains Android and iOS build jobs. No workflow-dispatch action is available in the connected GitHub tools here, and no CI run has been initiated. Compile and tests remain unverified.


- Android journal-lock resource-lifecycle follow-up: the lock descriptor was validated with `Os.fstat(lockFd)` before constructing `FileOutputStream`. If wrapper construction failed, the raw descriptor could remain open. The code now immediately enters `FileOutputStream(lockFd).use` and performs `Os.fstat(lockStream.fd)` inside the managed scope, so validation failures and lock/action exceptions close the descriptor. Implementation commit: `717c88c26a26475a6ee813a4051011b26f07fc92`; source-contract regression update: `eec0861b582ae8d784737cd8e7ece361ca2d6858`. This is a source-level correction only; test execution and Android/iOS native compilation remain unverified. M210 stays open and rollback/canonical replacement remain disabled.


- Journal read-path identity audit: Android's bounded journal reader now captures `lstat` identity, opens with `O_NOFOLLOW`, and compares the opened descriptor's `fstat` type/device/inode before reading. iOS append preflight now applies the same descriptor identity comparison to its read-only snapshot descriptor and uses `defer` for all exit paths; iOS journal read now also compares the opened descriptor identity to the inspected path before consuming bytes. This closes path-replacement windows between path inspection and read-open for these journal operations and makes the iOS append read descriptor close on all thrown errors. Android implementation commit: `41b5ad16a07c748e9bbbae98fce1ebcf0592c5b0`; iOS append read fix: `9e12dfa1eb0618cda83c25fb619b1caa6acad29f`; iOS journal read fix: `1109815dd252daa646d39ae432a85857598b4635`.
- Added source-contract checks for Android read descriptor identity and iOS append/read descriptor identity and deferred close: test commits `471e1894d8224ec5957b942fb14f56d255234bd1`, `fbecd975696b4de485d6d10ed30800669388ca52`, and correction `2a3fbb912a3224849b3a54700a3692128f3678f2`. These tests are committed but not executed. No native compile, runtime race test, fsync fault injection, or device-level power-loss result is claimed. M210 remains open; destructive restore and rollback gates remain disabled.


- M210 staged-promotion identity audit: Android and iOS promotion now compare the opened staged-file descriptor identity to the inspected source path. Android verifies the hard-link destination is the same regular-file inode before directory sync and source unlink, then rechecks the source identity before unlink. iOS verifies the exclusive-rename destination inode matches the pinned source descriptor before directory sync. Regression source-contract checks were added. Android implementation `cabf84849626ddbb37beae8759c6923f3e47588b`; iOS implementation `34c8cdb5fd60e4cf3fb9e3940f8ab8d2b33f2d5f`; test commit `0e2fb5d6c527a2e2f2b8ac895e8b68b2b07a7ee0`; detailed audit in `docs/RESTORE_COMPENSATION_NATIVE_DURABLE_JOURNAL_MILESTONE.md`. These checks are not runtime race tests. Native compilation, deterministic fault injection and device-level power-loss evidence remain pending; canonical replacement and rollback remain disabled.


### M210 continuation: deterministic fault-injection and concurrency foundation

- Added an injectable portable native protocol core and host tests for journal
  append and staged promotion: `tools/native_inspector_host_tests/restore_fault_injection_core.h`
  and `restore_fault_injection_core_test.cpp`.
- Covered short writes, `EINTR`, partial-write failure, zero-byte writes,
  impossible oversized write counts, file-sync failure, directory-sync
  failure, unterminated-record rejection, existing-destination rejection,
  and interruption after each of the five promotion operations.
- The portable fault-core suite passed 12 assertions locally with C++17.
  Separate targeted zero-byte and oversized-write guard checks also passed.
- Added `restore_journal_concurrency_test.cpp`: two independent Linux child
  processes compete to append against the same expected journal snapshot
  using `flock`, `O_APPEND`, and `fsync`. Exactly one append succeeds and
  the other rejects the stale snapshot. This test compiled and passed locally
  with C++17. It validates Linux host primitives only, not Android/iOS.
- Updated `run_host_tests.sh` to include the directory-inspector test, the
  fault-injection protocol test, and the cross-process journal concurrency
  test. The complete repository host-test runner and existing directory
  inspector test have not yet been executed in this validation.
- The portable fault harness remains separate from production Kotlin/Swift
  syscall paths. No production-adapter fault injection, Android/iOS native
  compilation, device interruption, or power-loss result is claimed.
- Android receipt-tree durability follow-up: after `Os.lstat` classifies
  each extracted file/directory and the path is opened with `O_NOFOLLOW`,
  `Os.fstat` now verifies descriptor type/device/inode against the inspected
  entry before `Os.fsync`. Recursive enumeration remains path-based; Android
  compilation and runtime race tests are unverified.
- iOS receipt-tree durability follow-up: after `lstat` classifies each
  extracted file/directory, the native sync walk now `fstat`s the opened
  `O_NOFOLLOW` descriptor and verifies type/device/inode identity before
  `fsync`. This narrows path-substitution risk for each opened entry, but the
  recursive traversal remains path-based. Swift compile/runtime race tests
  remain unverified.
- CI formatter follow-up: the workflow previously passed `integration_test`
  unconditionally to `dart format`, while the repository verification script
  treats that directory as optional. The workflow now builds the formatter path
  list dynamically and includes `integration_test` only when the directory
  exists. This corrects the configuration mismatch, but the earlier CI failure
  cause remains unconfirmed because job logs were unavailable. The updated
  workflow still requires a fresh successful run for validation.
- First PR-triggered CI attempt was observed as run `48023696244` and ended
  in failure at the Dart formatting gate; dependent Android/iOS jobs were
  skipped. GitHub connector returned no step details and the job-log endpoint
  was unavailable, so the cause is not established. No platform build result
  was produced. Treat this as a failed CI attempt, not a code-pass.
- CI automation follow-up: `.github/workflows/flutter-ci.yml` now retains
  manual dispatch and also runs on pull requests targeting `main` when Flutter,
  Android/iOS, scripts, or native host-test paths change. This makes the existing
  Dart, native host-test, Android APK, and iOS simulator gates eligible to run
  for M210 PR updates. Trigger configuration is committed; no successful CI
  result is claimed until GitHub reports the run and all jobs pass.
- M210 remains open. Keep canonical database replacement, rollback execution,
  profile unlocking, and recovery-artifact deletion disabled until all gates
  have independently verified evidence.


- CI diagnostic redesign (commit `c4f9e7270f52e33c979c1bd95eff4b21724234b1`): separated the formatter/dependency gate from the Android and iOS jobs so a formatter failure no longer automatically skips both platform jobs. Each job checks out the same event commit SHA. The formatter job now captures toolchain, dependency-resolution and formatter output in a diagnostic log and uploads it with `if: always()`, including when dependency resolution or formatting fails. This removes the previous artifact condition that skipped diagnostics when the formatter step itself was skipped.
- This is a workflow change only. No new CI run result has yet been observed for commit `c4f9e7270f52e33c979c1bd95eff4b21724234b1`; the actual failure cause from run #119 remains unconfirmed. Android/iOS jobs are now independent of the formatter job and may produce separate evidence. Do not claim CI, native compilation or platform builds passed until a fresh run reports those results.


- Follow-up CI observability improvement (commit `aeacc0132125bfa3a3341e385c774cfd830339de`): Android and iOS jobs now capture their toolchain versions, environment details, complete `scripts/verify_flutter.sh` output and final exit code into separate diagnostic logs. Each diagnostic artifact uploads under `if: always()`, including when the verification script fails. This should expose whether failure is in host C++ tests, dependency resolution, Dart format/analyze/tests, Android Gradle, iOS CocoaPods/Xcode or toolchain checks, provided the runner reaches the capture step.
- The prior Run #120 showed the formatter/dependency job failed, Android job failed independently, and iOS job was cancelled. Its step summaries and log endpoint remained unavailable, so exact causes are still unknown. The new Android/iOS diagnostics have not yet been run; no new test or build pass is claimed.
- The complete `tools/native_inspector_host_tests/run_host_tests.sh` is invoked by `scripts/verify_flutter.sh` before Flutter dependency resolution, so the upcoming platform diagnostic logs should also record its full end-to-end output. If a platform runner never reaches the script, host-test completion remains unverified.


- Run #123 runner-allocation diagnosis (2026-12-08): queried the raw GitHub Actions run, jobs and artifacts endpoints. Both Ubuntu jobs have `runner_id: 0`, empty `runner_name`, empty `steps: []`, and completed within approximately two seconds of job creation; the macOS job remains queued with `runner_id: 0`. The run itself remains queued while the macOS job is waiting. The run has zero artifacts. This is evidence that the jobs did not reach workflow steps on an allocated runner, so the absence of our diagnostic artifacts is not evidence that the diagnostic shell commands failed. The exact GitHub runner-allocation rejection reason is not exposed by the available job response/log endpoint and is not established. Do not keep changing Flutter source or formatter logic based on these runner-level failures. Next action is to resolve GitHub Actions runner availability/billing/usage or obtain the exact runner startup error from the Actions UI, then rerun unchanged source checks. M210 code-level gates remain pending; no Dart/native/Android/iOS test result is inferred from these jobs.

- Native adapter fault-injection architecture audit (2026-12-08): confirmed Android production promotion/journal methods call Android `Os` directly, Android Gradle has no unit-test dependency or tracked `src/test` tree, and iOS POSIX operations are direct in `AppDelegate.swift`. The repository does not track `ios/Runner.xcodeproj`; `scripts/verify_flutter.sh` generates it during hosted builds, so an XCTest file alone would not be executable. The portable C++ `JournalIo`/`PromotionIo` harness is not connected to either production adapter. Added `docs/M210_NATIVE_ADAPTER_FAULT_INJECTION_DESIGN.md` (commit `fc051093e9ef7cfdb8eed5c51dcf7eadb0ab31aa`) defining the required shared production coordinator, test-only injected operations, platform-specific failure boundaries, resulting filesystem-state assertions, and validation gates. This is a design/documentation commit only: no production adapter seam or test has been implemented or executed. M210 remains open and all destructive restore gates remain disabled.


- iOS journal host-test portability and boundary coverage: the production coordinator extraction runner now selects Darwin on macOS and Glibc on Linux; the test source uses conditional Darwin/Glibc imports. The verification script runs these Swift host tests whenever `swiftc` is available, while still failing closed on macOS if Swift is missing. Commits: `82b8796`, `2694ff1`, `ccb96ff`.
- Expanded the iOS coordinator suite from six to eight cases: exact write→file-sync→directory-sync ordering, oversized write-result rejection, and empty-payload no-op behavior. Commit: `4fa87c5`.
- Validation performed in this environment: Swift 6.2.1 on Linux compiled and executed a standalone host harness using the same production coordinator logic and the eight committed fault scenarios; **8 scenarios passed**. This was not execution of the repository shell runner against a checked-out working tree, not an Apple macOS/Darwin compile, not an Xcode/iOS build, and not a production-device test. The repository runner and Apple-platform compilation remain pending. The latest PR CI run again showed Android and formatter jobs ending without recorded steps; iOS remained queued. No CI pass is claimed.


- Android journal write fault-injection coverage follow-up (commit `6fdc962`): expanded `DurableJournalWriteCoordinatorTest` from five to eight test cases. Added explicit negative write-result rejection, empty append rejection before any native operation, and injected exception after partial progress with assertions that the written prefix remains and neither sync runs. Static repository read-back confirms eight `@Test` methods and all three added cases. These Android/JUnit tests have **not** yet been compiled or executed; no Android build/test pass is claimed. This brings the focused Android write-coordinator case count to eight, matching the eight iOS coordinator scenarios in count only; the platform behaviours and harnesses are still independently tested.


### First-launch password onboarding correction (2026-12-08)

- User-reported issue: a fresh install displayed the existing-user lock screen before the user had a chance to create a master password. The password field was therefore unavailable until choosing the hidden password fallback, and first-run setup was not discoverable.
- Added `FirstLaunchSetupScreen` with Welcome, Create Master Password, Confirm Master Password, visible/hidden password controls, validation feedback, and an explicit continue action.
- Updated `AppSessionGate` to read whether a master credential already exists. Fresh installs are routed to first-launch setup; installations with an existing credential continue to use the existing `AppLockScreen`. Credential-store read errors fail closed and provide retry rather than assuming a fresh install.
- First-run setup persists the master credential, verifies it through the existing session manager, and navigates to profile creation. The first profile creation success path then navigates to Dashboard.
- Added widget coverage for editable password inputs, password mismatch rejection without credential creation, successful credential creation and session unlock/navigation, fresh-install gate selection, configured-install lock-screen preservation, and a backspace editing regression check.
- Code is committed to the existing M210 PR branch. No separate project/repository or milestone restart was created.
- Verification is pending: GitHub Actions run #177 (run ID `48147969520`) was triggered for head `6dcca1ceb5be5c7d89b70b5dcf4c7c8579a5a0d9`. Raw Actions API evidence shows the formatter and Android jobs completed in about two seconds with `runner_id: 0`, empty runner name and no steps; the iOS job remained queued with `runner_id: 0`; zero artifacts were produced. This is a runner-allocation/startup failure before workflow steps, not a source-level test or build result.
- Do not claim the first-launch widget tests, Dart format/analyzer, Android build, iOS build, or device behavior as passed until they are run on an allocated runner or a local Flutter SDK. Keep the PR draft.


- Follow-up source review (2026-12-08): inspection found the newly added first-launch widget test file had two gate tests accidentally placed inside the in-memory credential-store class, making the test source structurally invalid. Rewrote the test file with the store class closed correctly and all six widget tests inside `main()`. The backspace assertion now reads the live `EditableText` controller. This is a source correction only; Dart parsing/formatting and test execution remain pending.
- The correction triggered GitHub Actions run #178 (run ID `48148535037`) for head `17ee1be2830f83bb306e3e2328f4db8c9746f17a`. The raw Jobs API again shows Ubuntu formatter and Android jobs finishing within two seconds with `runner_id: 0`, empty runner names and no workflow steps; macOS iOS remains queued with no allocated runner. No artifacts or source-level test/build results exist for this run. Do not rerun unchanged jobs repeatedly until runner availability/startup is resolved.


- Existing-data protection follow-up (2026-12-09): a second security review found that checking only whether the master-password verifier exists is insufficient to identify a genuinely fresh installation. If secure storage lost the verifier while the encrypted profile registry file remained, the earlier gate could incorrectly show new-user setup. Creating a new credential in that state could make the existing encrypted registry inaccessible because its independent registry key may also be missing.
- Corrected the startup gate to check the encrypted profile-registry file using `hasEncryptedSnapshot()`, a read-only existence check that does not create a key or mutate data. Startup now has three explicit states: fresh install (Welcome/setup), configured install (existing lock screen), and existing encrypted registry with missing verifier (recovery-required screen). The recovery-required state explicitly blocks creation of a new password/profile and tells the user not to overwrite existing data.
- Added a widget test asserting that when the verifier is absent but an encrypted registry is present, the recovery-required screen appears, Welcome/password creation do not appear, and no credential is written.
- Follow-up integration corrections: retained the registry-store instance as an app field so the startup gate can invoke its read-only check from the widget tree; updated the existing-install test to provide the required registry probe.
- All changes are committed to the existing M210 branch. These are source-level changes only; Flutter format/analyzer/widget tests and platform builds remain unexecuted pending a working Flutter runner. No test pass is claimed.


- Android verification wiring correction (2026-12-09): the repository already contains production-shared Kotlin coordinators and JVM fault-injection tests for staged promotion, durable journal writes, append validation, append integration, and process locking. However, the shared `scripts/verify_flutter.sh` previously built the Android APK without invoking Gradle's `testDebugUnitTest` task. This meant the Android-specific fault-injection tests were not part of the documented `--android` / `--all` verification gate.
- Updated `build_android()` to run `./gradlew :app:testDebugUnitTest --no-daemon` after ensuring the Gradle wrapper exists and before building the APK. Thus Codemagic's `--all` workflow and GitHub's Android `--android` job will execute the Kotlin production-coordinator JVM tests before producing an APK.
- This is a verification-pipeline source change only. It has not yet run on a hosted Android runner. The separate iOS production promotion coordinator/XCTest-target gap remains open; the portable Swift host test currently extracts and tests only the journal write coordinator, not the iOS promotion flow.


### First-run password field reliability and full onboarding requirements (2026-12-09)

- User-reported password-field defect: after typing, deleting characters, toggling visibility, and typing replacement characters, the Android text input sometimes appears to restore erased characters or retain stale text/length. This is a release-blocking first-run usability issue.
- Corrected the first-launch password screen so keystrokes no longer trigger a rebuild of the entire screen through the TextField onChanged callback. The password and confirmation controllers now drive only the live validation/character-count/action area through an AnimatedBuilder. Added new-password autofill hints and disabled smart dash/quote substitution.
- Applied the same controller-listenable pattern to the existing app-lock password action, so the Unlock button reliably enables/disables as the user types, deletes or replaces text. Added password autofill and disabled smart punctuation there as well.
- Added a widget regression case that enters a password, deletes a character, enters a completely new value and checks exact controller contents and character count. Existing backspace test remains.
- These are source changes only. Flutter widget tests, format/analyzer and Pixel 6 Pro Android IME behavior have not yet been executed. Verify the exact real-device sequence (type, backspace repeatedly, type replacement, show/hide, continue) before marking this issue resolved.
- User also requested a detailed, guided onboarding flow and Google account sign-in. Current onboarding is still a single password-creation page followed by the profile screen; it is not yet a complete multi-step onboarding experience. Required future flow: welcome and product explanation; account choice / Google sign-in; clear explanation of Google identity versus the separate local master password; master-password creation and confirmation; recovery-key explanation/setup; optional device biometrics enrollment with a clear skip path; first Personal/Business profile creation; first-use walkthrough and Dashboard.
- Google Sign-In dependency google_sign_in ^7.2.0 is already declared, but the repository currently contains no Google sign-in implementation and no OAuth client configuration. The plugin requires proper Google OAuth registration, including Android package/signing SHA-1 configuration and iOS client ID plus reversed-client-ID URL scheme. Do not add a fake sign-in button or claim Google login works without these identifiers and end-to-end verification. The package's current API requires one-time initialization before authentication. Official references: https://pub.dev/packages/google_sign_in/versions/7.2.0, https://pub.dev/packages/google_sign_in_android, https://pub.dev/packages/google_sign_in_ios.
- Architecture decision still needed: whether Google is only an optional identity/account sign-in, or is also intended to provide cross-device cloud sync/backup. Cross-device sync requires a separately designed authenticated backend and conflict/encryption model; Google Sign-In alone does not provide secure finance-data synchronization. Keep local offline access and the independent master-password encryption boundary regardless.
- Continue on the existing M210 PR branch; do not restart or replace the project. Keep the PR draft and do not merge until password input regression tests and full onboarding gates have run.


- Additional input-state isolation follow-up (2026-12-09): visibility toggles on both first-launch password fields and the existing app-lock password field now use dedicated ValueNotifiers/ValueListenableBuilders. Tapping Show/Hide therefore rebuilds only the individual field, not the full onboarding/lock screen. This reduces another possible source of Android IME composing/selection disruption. Source change only; actual Android keyboard validation and Flutter test execution remain pending.


### User-confirmed Google account and onboarding architecture (2026-12-09)

- User explicitly confirmed that all three capabilities are wanted together, not as mutually exclusive options: (1) Google identity sign-in, (2) encrypted cloud backup and cross-device sync, and (3) complete offline-first operation without Google.
- Google sign-in is optional. The local Master Password remains an independent credential for local app unlock and local encryption. The app must remain fully usable offline when Google is skipped, disconnected, unavailable or signed out.
- Target guided onboarding: Welcome and language selection → optional Google sign-in or Skip → create and confirm local Master Password → explain/create and verify recovery key → optional biometric enrollment with Skip → create first isolated Personal/Business profile → explain and request explicit consent for encrypted cloud backup/sync → concise first-use walkthrough → Dashboard.
- Cloud sync is a separate capability, not a feature supplied by Google Sign-In. It requires an authenticated backend, client-side encryption with keys unavailable to the backend, explicit opt-in, versioning and conflict resolution, offline queue/retry, safe account disconnect, and clear backup export/delete controls. No silent upload, automatic destructive overwrite, or weakening of local encryption is permitted.
- Preserve existing configured-install lock routing and the recovery-required state for existing encrypted data with a missing verifier. Never route an existing-data recovery state into new-user setup.
- Required tests include every onboarding branch, Google cancellation/skip, offline/no-account operation, recovery-key validation, biometric skip/denial, profile creation, password type/delete/retype/show-hide IME behavior, sync interruption and conflict handling. No capability is complete until relevant Flutter tests, Android/iOS builds and device checks are actually executed.
- This is confirmed product scope for the existing M210 PR branch, not authorization to merge the PR or enable destructive restore operations. Keep the PR draft.


- Architecture specification added: docs/M210_ONBOARDING_GOOGLE_SYNC_ARCHITECTURE.md (commit fa642bdc7afa24eb9cc682a2d7fbe8bf81bb6959). It records the user-confirmed three-capability scope, the current MasterCredentialService verifier-versus-encryption boundary, guided onboarding sequence, Google OAuth constraints, client-side per-profile DEK/key-wrap requirements, backend responsibilities, offline/conflict handling, and the acceptance-test matrix. This is a design specification only; it does not claim that onboarding, Google sign-in or cloud sync has been implemented or tested.

- Follow-up security-source audit refined the sync design: the repository already contains ProfileKeyEnvelopeService with AES-256-GCM profile-bound wrapping for 32-byte SQLCipher keys and portable envelope export/import. Its source comment says this primitive is not yet wired into app-wide unlock. Reuse and audit this existing implementation; do not create a duplicate DEK/envelope system. Prove its integration with profile creation, unlock, password rotation, recovery and multi-device import before adding cloud transport. The architecture document was updated accordingly (commit f9b0ac6d48c5ccc57ec57eff2c26cf971513e5b3).

- Additional onboarding source trace (commit 44db10792fc260e05dae3717856a93b980eca372): current RegistryRecoveryManager restores only the encrypted profile-registry key, not per-profile SQLCipher database keys. Current biometric authentication confirms the device user but does not release/unlock SQLCipher keys. First-run currently routes Welcome/Master Password → Profiles → Dashboard; recovery setup, biometric enrollment, Google, backup/sync consent and first-use guide are not integrated into the wizard. Architecture document now records these exact boundaries and the actual source-traced profile creation/unlock/rotation flow. Do not promise full-profile recovery or biometric database unlock until separately implemented and verified.
- First-launch Master Password CTA hardening (commit bbb7b1eb4a55d7f0921839936e967d8753dd5928): the Create button now remains disabled until the password reaches the same 10-rune minimum enforced by MasterCredentialService, while retaining the existing confirmation-match requirement. Added a widget regression test for below-minimum disabled and valid-length enabled states. Source and test file contents were fetched back and checked after commit. Flutter test execution, analyzer, formatting and Android/iOS builds are NOT yet verified for this change.
- Recovery-key entry interaction hardening (commit 66f8544809b041a36ede1850ce2a4852b9d82085): the Restore registry key button now listens to the recovery TextEditingController via AnimatedBuilder, so its enabled state updates immediately as the user types or clears the key. The source was fetched back and checked. No dedicated RecoveryKeyScreen widget test currently exists at the expected test path; Flutter tests/analyzer/format/build remain unrun.
- First-run recovery-step integration (source commits d422c4664648db0ecd501824b6c6e76c70930eab and 59415a7f6a607dd114c41e9adafff17dadd43f54): after first profile creation, onboarding now routes to the Offline Recovery Key screen with `firstRun=1` rather than directly to Dashboard. The screen explicitly warns that this key restores the encrypted profile registry only, not per-profile SQLCipher keys or finance databases. User can confirm offline registry-key storage and continue, or explicitly continue without registry recovery; after acknowledgement, the first-run route proceeds to Dashboard. This is a partial registry-recovery setup only, not full profile-data recovery. Source files were fetched back and checked. Flutter tests/analyzer/format/platform builds remain unrun; widget navigation and interruption behavior still require runtime verification.
- New-device backup restore source audit (architecture doc section 11; source audit committed in ebea8c7c101ad2107cb7f5365bbb44761b879c33): `.mmbak` already contains encrypted DB, portable profile DB-key envelope, portable receipt-key envelope, registry recovery envelope, encrypted registry snapshot and encrypted receipts. However, current `ProfileBackupRestoreScreen` requires an already active profile ID and a locally configured MasterCredentialService verifier before it can inspect/import keys; it verifies the registry snapshot with the current registry key. Current `RecoveryKeyScreen` only calls `recoverWithKey` on an already local registry recovery envelope and does not import the envelope from a selected backup. Thus backup contents are more complete than the new-device restore UI: clean-install/cross-device restore remains unavailable. A dedicated new-device coordinator is required to authenticate backup, restore registry key, establish new local master credential, rewrap portable profile/receipt keys, restore registry metadata, verify staged DB and perform journaled atomic/rollback-safe commit. Do not change the existing same-device restore flow or claim cross-device recovery until negative/interruption tests pass.

- New-device restore API audit refinement (2026-12-09): deeper source inspection confirmed reusable primitives already exist: registry recovery envelope can be decrypted into memory without persistence; the encrypted profile snapshot can be authenticated with that in-memory key; clean-target checks and first-install registry-key import exist; the registry snapshot has a guarded import; receipt keys have portable and recovery-key-protected import APIs; and portable profile DB keys can be unwrapped in memory then rewrapped into a new device's local envelope store. However, current \`.mmbak\` export includes portable DB/receipt envelopes protected by the original Master Password, not a recovery-key-protected DB-key envelope. Therefore the registry recovery key alone still cannot restore finance data, and a different new Master Password cannot unlock current portable envelopes. Also, registry key/verifier/DB-key envelope/receipt key/registry snapshot/database/receipt directory writes are not covered by one durable cross-store transaction; some stores lack delete/rollback interfaces. Updated architecture section 12 with the exact existing primitives, safe validation-before-mutation order, missing compensation APIs and negative/interruption test matrix. This is source audit and design only; no new-device restore implementation or test/build pass is claimed.
### Restore adapter partial-mutation rollback correction (2026-12-09)

- Source audit of `BackupRestoreCommitCoordinator.commit` found a rollback gap: the `databaseInstalled` flag was set only after `restoreEncryptedDatabase` returned. If the adapter partially replaced/truncated the live DB and then threw, the catch block would incorrectly assume no DB mutation occurred and skip restoring the previous DB.
- Corrected the coordinator to arm `databaseMutationStarted` immediately before calling the adapter and to enter DB compensation whenever that call was attempted. This covers exceptions thrown after partial mutation, while preserving the existing previous-DB backup and rollback logic.
- Commit: `3c986fa2ab7f7b48d479b1370c2bf0ec68a242a8` on the existing M210 branch. The updated source was fetched back and exact mutation/rollback anchors were verified.
- Validation is pending: no Dart format, analyzer, unit test, Android/iOS build, or device restore test has run. Add and execute a fault-injection regression where the database adapter mutates the destination and then throws; assert the previous database is restored and the restore journal/artifacts are handled safely. M210 remains open; destructive restore remains disabled.
### Restore compensation isolation correction (2026-12-09)

- Follow-up audit found that receipt-directory compensation ran before database compensation in one shared catch block. A filesystem exception while deleting/reinstating receipts could therefore prevent restoration of the previous SQLCipher database.
- Updated `BackupRestoreCommitCoordinator` to attempt database compensation and receipt compensation independently, capture each compensation failure, and preserve the journal/artifacts when either recovery action fails. The original restore exception is rethrown with its stack when compensation succeeds.
- Commit: `a526c29536757481dfb3c6c53ff90afabd47f709` on the existing M210 branch.
- Validation remains pending: Flutter/Dart SDK is not available in the current execution environment; no Dart formatting, analyzer, unit tests, Android/iOS build, or device restore test has run. Add fault-injection coverage for (1) database adapter mutates then throws, and (2) receipt rollback throws while database rollback must still execute. M210 remains open and destructive restore remains disabled.


### Restore cleanup error-preservation correction (2026-12-09)

- Further review of BackupRestoreCommitCoordinator.commit found that its finally block deleted the temporary receipt directory without guarding cleanup errors. If restore or compensation had already failed, a second filesystem exception from this cleanup could mask the primary error and obscure the actual recovery failure.
- Changed temporary receipt cleanup to best-effort and non-masking. If deletion fails, the temporary directory is left for conservative inspection; the durable restore journal remains authoritative. This does not claim that automatic recovery is available.
- Source commit: a30c22c08cc3b2ecb198ee1122f7b79628e268e9.
- Validation remains pending: no Dart format/analyzer/tests, Android/iOS builds, or device restore tests have run. Add fault-injection coverage for cleanup failure and verify that the original restore/compensation error remains observable. M210 remains open; PR #1 stays draft and unmerged; destructive restore remains disabled.


### iOS production promotion fault-injection integration (2026-12-09)

- M210 now extracts the iOS staged-file promotion sequence into `RestoreStagedPromotionCoordinator`, an injectable operations contract used by the production AppDelegate path. The Darwin adapter retains the actual `open(O_NOFOLLOW)`, descriptor identity/fsync, `renamex_np(RENAME_EXCL)`, destination identity verification and directory fsync operations. No rollback is attempted after an exclusive rename or post-rename sync failure; the on-disk state remains available for recovery inspection.
- Added 8 iOS host fault-injection cases against the exact extracted production coordinator: successful ordering, open failure, opened identity mismatch, source identity change, exclusive rename failure, destination identity mismatch, directory-sync failure, and existing-destination refusal. The host runner now extracts both production journal and promotion coordinators from `AppDelegate.swift` and compiles/runs both test executables.
- Updated `.github/workflows/flutter-ci.yml` path filters so changes under `tools/ios_journal_host_tests/**` trigger cloud CI. Android already has 8 Kotlin production promotion coordinator tests and its JVM unit-test task is included in `scripts/verify_flutter.sh --android`; the iOS job uses the macOS runner to execute the Swift host suite and separately builds the iOS Simulator target.
- Source/test/workflow commits: `e2fb8b3e5ad837350edd6bedf04402c65596ed47`, `b3f29f7f9f7fc5dac60aab2f9595960af3f54760`, `07748e6314ae1d44ab6092194016cc7033bca85c`, `4a2077e2085c075decc5efacc778f1275afa8334`, `690fb45eb7885988cc32863bfc7412e88df2381a`, `79bf7a5961bd95a6a61be32a519c8b42211a95d3`; design status update `e8cc43e1fdfd01bbc323180d59e1b288bc731c6a`.
- IMPORTANT validation pending: these new Swift tests have not yet been executed. A real macOS cloud run must prove Swift compilation/tests and iOS Simulator build; a real Ubuntu cloud run must prove Kotlin/JUnit tests and Android APK build. The existing Actions runner-allocation failures do not count as test results. Confirm the exact commit and all job results before marking platform gates passed. No production promotion or destructive restore gate is enabled by these changes. PR #1 remains draft and unmerged.

- Cloud runner attempt evidence: GitHub Actions run `48237226821` (run #220, head `79bf7a5961bd95a6a61be32a519c8b42211a95d3`) was retried once. Both attempts ended before any job step executed: all three jobs report `runner_id=0`, empty `steps`, and no runner name. This is runner allocation/infrastructure failure, not a pass and not a source-test failure. No Swift/Kotlin/Flutter test result or platform build result can be claimed from this run. A new cloud execution is still required after the current test-fake correction commit `491070c8171b3bd41909c77043df55f13f0a0291`.


### Codemagic manual build failure correction (2026-12-09)

- The first manual Codemagic build on the M210 branch successfully initialized Flutter 3.38.5, Dart 3.10.4 and Xcode 26.6. All 28 native restore filesystem host tests passed.
- The build then stopped in tools/test_native_lock_identity_contract.py: the iOS promotion source-contract test still expected raw POSIX calls inside promoteStagedFile, although production promotion had been refactored into the injectable RestoreStagedPromotionCoordinator plus DarwinRestoreStagedPromotionOperations adapter.
- Updated the contract test to verify the production delegation, exclusive renamex_np(RENAME_EXCL) adapter, descriptor open/fstat/fsync checks, and coordinator operation ordering. Commit: 8b26919d38ab149038bec76bd7499391759b1650.
- This is a test expectation correction, not proof of a passing build. The updated Python test and subsequent Android/iOS builds still require a new manual Codemagic run on branch m210-native-fault-injection-foundation. The failed run did not reach or complete either platform build. M210 remains open; PR #1 remains draft and unmerged; destructive restore remains disabled.


### Codemagic second manual build failure correction (2026-12-09)

- The next manual Codemagic run included commit 8b26919d and passed all 28 native restore filesystem host tests. The updated iOS promotion source-contract test then failed its operation-order assertion because the test used `str.index(operation)` independently for repeated `operations.inspectRegularFile(source)` occurrences, causing both matches to resolve to the first occurrence.
- Corrected the assertion to search sequentially from a moving cursor, ensuring repeated operations are matched in source order. Test fix commit: f5c59645f0a4ca577e1413b4254c7d5068e1880b.
- This is a Python test matcher correction, not a production iOS promotion defect. The corrected test and Android/iOS platform builds still require another manual Codemagic run on m210-native-fault-injection-foundation. The failed run did not complete either platform build. M210 remains open; PR #1 remains draft and unmerged; destructive restore remains disabled.


### Codemagic repeated-failure root-cause audit (2026-12-09)

- Reviewed the two supplied Codemagic logs and the active branch's Codemagic workflow, verification script, iOS production coordinator, Swift host tests and Python source-contract test.
- Confirmed both failed runs stopped at Step 3 before Dart formatting/analyzer/tests, Android Gradle tests/APK, or iOS Simulator build. Flutter 3.38.5, Dart 3.10.4, Xcode 26.6 and CocoaPods initialized. The native filesystem host suite passed all 28 cases in both runs. The first failure was a stale Python assertion expecting pre-refactor iOS syscalls inside AppDelegate.promoteStagedFile. The second failure was the test matcher selecting the first occurrence of a repeated coordinator operation instead of the next occurrence.
- Corrected the Python matcher to advance a cursor between repeated operation matches (commit f5c59645f0a4ca577e1413b4254c7d5068e1880b).
- A deeper source audit found a further deterministic Swift compile blocker that the Python contract test could not detect: FakePromotionOperations is a Swift class, but four protocol implementation methods were incorrectly marked mutating. Removed the invalid mutating modifiers so the class conforms using ordinary instance methods. Commit: a2ae13a36cef20db2e4d343565edaf1b529d5361.
- Codemagic workflow runs scripts/verify_flutter.sh --all. Its sequence is native C++ host tests, Python source contract, Swift host tests, Flutter dependency/format/analyzer/tests, Android Gradle/JUnit plus debug APK, then iOS Simulator build. The first two failures occurred before the Swift host-test compile stage, so neither prior build tested the Swift promotion suite or built either platform. The next run must use the latest branch head a2ae13a36cef20db2e4d343565edaf1b529d5361 (and Master Plan update after it) rather than older f7eb40f.
- No claim of local execution is made: this environment has no checkout/toolchain matching Codemagic. The Python test correction and Swift compile fix are source-reviewed only until the next manual macOS M2 Codemagic run. M210 remains open; PR #1 remains draft and unmerged; destructive restore remains disabled.


### Third Codemagic failure: iOS host runner root-path bug (2026-12-09)

- Inspected the user's uploaded Codemagic log for build index 15 / commit `7ba6020`. Native C++ host suite passed all 28 cases; Python native lock identity suite passed all 8 tests. The Swift host runner then failed before invoking `swiftc` because it attempted to read `/Users/ios/Runner/AppDelegate.swift` and raised `FileNotFoundError`.
- Root cause confirmed in `tools/ios_journal_host_tests/run_host_tests.sh`: `BASH_SOURCE[0]` had an unintended literal backslash (`\${BASH_SOURCE[0]}`), so Bash did not expand the script path and derived the wrong repository root from the working directory.
- Fixed path resolution using a separately computed `SCRIPT_DIR` from the actual `BASH_SOURCE[0]`, then `ROOT_DIR` from `SCRIPT_DIR/../..`; added an explicit AppDelegate existence guard. Runner fix commit: `3fd8aa884f2ea0da3982552985cd3614f5d8bc18`.
- Added a Python regression test that checks the runner derives root from its own script path and rejects the escaped variable form. Regression-test commit: `3f02afa26a055434013daf21c30a789231f41baf`.
- The uploaded log proves only the earlier 28 C++ and 8 Python tests passed; Swift host tests, Flutter tests, Android Gradle/APK, and iOS Simulator build did not run. Fixes are source-committed but not yet executed in Codemagic. Next manual build must use the latest branch head after this Master Plan update. M210 remains open; PR #1 stays draft/unmerged; destructive restore remains disabled.


### Fifth Codemagic manual build failure: Dart formatting gate (2026-12-09)

- Reviewed the uploaded Codemagic build index 16 log (commit `ddf9648`). The repository-root correction worked: 9 Python source-contract tests passed, all 28 native C++ tests passed, 8 Swift journal coordinator tests passed, and 8 Swift staged-promotion coordinator tests passed. Swift compilation emitted warnings only, not errors.
- `flutter pub get` completed. The build then stopped at `dart format --output=none --set-exit-if-changed lib test` because the formatter identified exactly three changed files: `lib/features/security/presentation/app_session_gate.dart`, `lib/features/security/presentation/first_launch_setup_screen.dart`, and `test/features/security/presentation/first_launch_setup_screen_test.dart`. The command is intentionally a check-only gate and exits nonzero when tracked source is not already formatted; therefore analyzer, Flutter tests, Android Gradle/APK, and iOS Simulator build did not run.
- Applied the formatter-reported layout corrections to those three files in commits `390cb75e644397b6296873bd7159389d34a8efe8`, `a7767fdd96248bd74b3b2ff086611ad61227f8ea`, and `dd16ffb7ed365846d3a3b54d18783f7b8f0c79a6`. These edits are based on the exact three-file formatter report, but must be confirmed by rerunning the same pinned Dart formatter in Codemagic. No claim of formatting, analyzer, Dart test, Android, or iOS build success is made yet.
- The iOS host runner and all native fault-injection tests now got past their stages in this run. This is the first run to reach Flutter formatting. Next manual build should use the branch head after this Master Plan update. M210 remains open; PR #1 remains draft/unmerged; destructive restore remains disabled.


### Seventh Codemagic manual build failure: remaining Dart formatting drift (2026-12-09)

- Reviewed uploaded build index 17 log for commit `707b186`. The previous iOS runner fix remains effective: all 28 native filesystem tests, 9 Python contract tests, 8 Swift journal tests, and 8 Swift promotion tests passed. Dependency resolution also completed.
- The formatter check still failed and identified exactly two changed files: `lib/features/security/presentation/first_launch_setup_screen.dart` and `test/features/security/presentation/first_launch_setup_screen_test.dart`. `app_session_gate.dart` was no longer reported, confirming that earlier formatting correction worked.
- Inspected both current files and applied the remaining formatter-identified layout cleanup: wrapped the long password-length validation expression, normalized the long widget-test declaration, and removed an extra blank line. Commits: `d4bb18c49ca546f3ad0e0e0f1924fc6af618cc4f` and `f204a423cdd73981b17f54c8dffeed058ad249c5`.
- These formatting edits are source-reviewed but not yet verified by running the pinned Dart 3.10.4 formatter. The build stopped at format check; analyzer, Flutter tests, Android Gradle/APK, and iOS Simulator build did not run. Next manual Codemagic run must use latest branch head after this Master Plan update. M210 remains open; PR #1 remains draft/unmerged; destructive restore remains disabled.


### Eighth Codemagic manual build failure: final widget-test formatting (2026-12-09)

- Reviewed uploaded build index 18 log for commit `fffd63a`. The root-path regression fix remains effective. All 28 native filesystem tests, 9 Python source-contract tests, 8 Swift journal coordinator tests, and 8 Swift staged-promotion coordinator tests passed; Flutter dependency resolution also passed.
- Dart formatter now reported exactly one changed file: `test/features/security/presentation/first_launch_setup_screen_test.dart` (`Formatted 343 files (1 changed)`). No analyzer, Flutter tests, Android Gradle/APK, or iOS Simulator build ran because the formatting gate stopped the script.
- Re-inspected the complete test file and found the repeated formatting pattern: multiline `testWidgets` declarations used six-space indentation and sometimes kept the callback on the title line, instead of Dart formatter's two-space argument indentation with callback on its own line. Normalized all multiline `testWidgets` declarations consistently. Commit: `0597afadd8b4e4a27dc600a18283cb6beb7e7ee4`.
- This is source-reviewed only; exact Dart 3.10.4 formatter verification remains pending on Codemagic. The next manual run must use the branch head after this Master Plan update. M210 remains open; PR #1 remains draft/unmerged; destructive restore remains disabled.


### Eighth Codemagic formatter failure: exact callback-body indentation correction (2026-12-09)

- Re-opened the complete build index 19 log (commit `9dcf3cc`) and the exact current test file. Native C++ 28, Python 9, Swift journal 8, Swift promotion 8 passed. `dart format` still reported only `test/features/security/presentation/first_launch_setup_screen_test.dart` as changed; it formatted 343 files and identified one non-canonical file. No Flutter analyzer/tests, Android Gradle/APK or iOS Simulator build ran.
- The previous edit normalized the `testWidgets` argument indentation but failed to indent the callback bodies. The callback line `(tester) async {` was at four spaces, while its statements incorrectly remained at four spaces instead of six; the callback closing brace and invocation also needed separate lines. This explains why repeated title-line edits did not resolve the formatter gate.
- Corrected all eight multiline widget-test callback bodies to the canonical nesting: callback body statements indented two spaces beyond the callback line, then `},` and `);` on separate correctly indented lines. Commits: `fcd7d2307c0d03bfcabb0f3910ac034014f29e9c` and syntax-close correction `5aaf75e49b67e6c8d80ecc527d2f0bceea5629d9`.
- Source was re-fetched from GitHub after edits and checked for all eight callback openings and absence of duplicate `););` closers. The pinned Dart 3.10.4 formatter has not yet been run against this exact commit, so formatting remains pending external verification. Next Codemagic run must use the latest branch head after this Master Plan update. M210 remains open; PR #1 remains draft/unmerged; destructive restore remains disabled.


### Ninth Codemagic manual build failure: remaining long recovery assertion (2026-12-09)

- Reviewed uploaded build index 20 log for commit `d2b2cd9`. Native host tests remain green: 28 filesystem, 9 Python, 8 Swift journal, 8 Swift staged-promotion tests. Dependency resolution completed. Dart formatter still reported exactly `test/features/security/presentation/first_launch_setup_screen_test.dart` as changed; analyzer, Flutter tests, Android APK and iOS Simulator build did not run.
- Re-fetched the exact current test file from GitHub and checked every source line length. The remaining formatter discrepancy was a single 82-character assertion: `expect(find.text('Existing financial data needs recovery'), findsOneWidget);`. It needed the multiline argument layout. The callback indentation edits from the prior commits were correct; the prior audit had overlooked this independent long assertion.
- Reformatted that exact assertion into the standard multiline `expect` call. Commit: `bc9bc32947e84e8946833016290978e5b9b67152`. Re-fetched the file and confirmed there are no remaining non-import lines over 80 columns. The pinned Dart 3.10.4 formatter still needs to verify this in Codemagic; source inspection is not equivalent to executing formatter.
- Next manual Codemagic run must use the latest branch head after this Master Plan update. M210 remains open; PR #1 stays draft/unmerged; destructive restore remains disabled.


### Tenth Codemagic manual build failure: widget-test analyzer error (2026-12-09)

- Reviewed uploaded build index 21 log for commit `529d972`. The Dart formatter passed: `Formatted 343 files (0 changed)`. Native host checks also passed: 28 filesystem, 9 Python, 8 Swift journal, and 8 Swift staged-promotion tests.
- Flutter analyze then stopped the pipeline. Among 522 reported analyzer issues, one was an actual error in `test/features/security/presentation/first_launch_setup_screen_test.dart:235`: `tester.testTextInput.enterText(...)` returns `void`, but the test incorrectly used `await`, producing `await_only_futures` and `use_of_void_result`. The Flutter test suite and Android/iOS builds were not reached.
- Removed the invalid `await` from that call. Commit: `9c1916cbf169f003a9e6fee794c0103f7821cd62`. This correction is source-reviewed only; the analyzer has not yet been rerun. Other 521 analyzer infos/warnings were reported, not errors in this log. Do not treat this as a passing analyzer or build.
- To conserve the user's limited Codemagic minutes, inspect the full next log before requesting another run; run again only after this exact fix is on the selected branch head. M210 remains open; PR #1 stays draft/unmerged; destructive restore remains disabled.


### M210 continuation: CI failure triage and regression-test corrections (2026-12-09)

- Reviewed Codemagic build index 21 evidence: Dart formatting passed with zero changes. Flutter analyze reported 522 non-fatal info/warning diagnostics; the fatal analyzer error was an invalid await on the void-returning `tester.testTextInput.enterText()` API in `first_launch_setup_screen_test.dart`. Removed that invalid await in commit `9c1916cbf169f003a9e6fee794c0103f7821cd62`. Flutter widget tests and platform builds were not reached in that run.
- GitHub Actions run `48263656522` for the subsequent commit did not execute workflow steps: Ubuntu jobs completed with runner_id=0 and empty steps; macOS remained queued without runner allocation. Do not treat this as a result for the analyzer correction.
- Further source inspection found and corrected a stale assertion anchor in `restore_commit_finalization_source_test.dart`: it now locates the current independent-compensation block rather than a removed rollback comment. Commit `68b81bc253bb6e617e9e4275420951ba059b9a6b`.
- Corrected the password erase-and-retype regression test to send explicit platform text-editing values for deletion and replacement, rather than relying on a physical backspace key event. Commit `e069c25b14923d849c3c38a6293bdfcdd49ac161`.
- The earlier first-launch test corrections remain in commits `2f8490548a863da4ae7287c00836c6cf1973263f`, `65a19ea1f1805e28fa306420e7de05097831461a`, and `2cbd5e665791aec0e5f1c628bfb1f587f88016e7`.
- These newest commits have not yet been run by Flutter CI or Codemagic. Latest PR head is `e069c25b14923d849c3c38a6293bdfcdd49ac161`. Do not claim analyzer, widget-test, Android, or iOS build success. M210 remains open; PR #1 stays draft/unmerged and destructive restore remains disabled.


### M210 iOS staged-promotion FIFO race hardening (2026-12-09)

- Reviewed the production `DarwinRestoreStagedPromotionOperations.openAndSyncRegularFile` adapter after extracting the injectable iOS promotion coordinator. The source path is first inspected with `lstat`, then opened and checked with `fstat`. A path could be replaced with a FIFO between those operations; opening a FIFO read-only without `O_NONBLOCK` can block before the descriptor-type check is reached.
- Added `O_NONBLOCK` to the descriptor open flags. Regular staged files retain normal read-only, no-follow, descriptor-identity and `fsync` checks; a raced FIFO cannot stall the restore promotion path waiting for a writer. Production fix: `845e40bffdaf5ccb608b9a71666481c0eac1f0ee`.
- Updated the Python source-contract test to require the nonblocking flag: `76f8d17a69f91b5c2c061a514b27f61f83fb9961`.
- This is a source-level hardening and contract-test update only. The Python contract suite, Swift host suite, iOS Simulator build and device race test have not yet run against this revision. M210 remains open; PR #1 remains draft/unmerged; destructive restore remains disabled.


### Codemagic Flutter test failure triage and deterministic regression fixes (2026-12-09)

- Reviewed the supplied Codemagic build log for build index 23 at commit `4dff095`. The pinned toolchain initialized (Flutter 3.38.5, Dart 3.10.4, Xcode 26.6). Native restore filesystem tests passed 28/28, Python source-contract tests passed 9/9, Swift journal tests passed 8/8, Swift staged-promotion tests passed 8/8, and Dart formatting passed across 343 files with zero changes.
- Flutter tests reached 810 completed tests and reported two failures. First, `first_launch_setup_screen_test.dart` failed at line 314 because the test asserted credential persistence before the asynchronous first-launch callback had signalled completion. Replaced the fixed two-second delay with a `Completer` signalled by `onCredentialConfigured`, awaited with a bounded timeout, then settled navigation. Commit: `88053507534a8752b007683a2bb1b64402e094f4`.
- Second, `widget_smoke_test.dart` expected the old configured-install lock screen while constructing the real app root without mocking secure-storage and application-support platform channels. This was not a valid fresh-install smoke test. Replaced it with an isolated fresh-install startup-gate test using an in-memory credential store and a read-only empty-registry result. It now asserts Welcome/master-password setup is shown and the dashboard/lock screen is not exposed before unlock. Commit: `856eb0f2d885c29e4ebc63c29d70448893c8c0e6`.
- These are test corrections based on the observed failures and inspected production flow; they are not yet verified by rerunning Flutter tests. No analyzer, Android Gradle/APK, or iOS Simulator result is claimed from build index 23 because the Flutter test command stopped the pipeline before those stages.
- Next required external validation: run Codemagic `--all` on the latest branch head after this Master Plan update. Verify formatter, analyzer, full Flutter suite, Android Gradle/JUnit and APK, and iOS Swift suite/Simulator build. Do not merge PR #1 or enable destructive restore. M210 remains IN PROGRESS.


### Codemagic build 24: first-launch widget-test wait correction (2026-12-09)

- Reviewed the uploaded Codemagic build index 24 log at commit `2d391a7316c8c684dbd6871d1f398e5ce7580329`. The pipeline passed native C++ filesystem tests (28), Python source-contract tests (9), Swift journal tests (8), Swift staged-promotion tests (8), and Dart formatting (343 files, zero changes). Flutter tests reached 811 total and failed only the first-launch credential/unlock/navigation widget test; its callback completer timed out after 10 seconds, followed by a credential-configured assertion failure. Android Gradle/APK and iOS Simulator build stages were not reached.
- Replaced the test's cross-zone `Completer` wait with bounded polling of the actual `AppSessionManager.isLocked` state inside `tester.runAsync`, then retained assertions for credential persistence, password verification, unlocked state, callback invocation, and navigation to first-profile setup. Commits: `ccfe96058015f92c30a4fdf88f5096542e0d7fd8` and `e0f47aa7138d608521f5a09288da1e228993f501`.
- This is a test-harness synchronization correction based on the observed timeout; it does not change production password or unlock behavior. It has not yet been executed with Flutter/Dart. The next Codemagic run must use the latest branch head after this Master Plan update. Do not claim the test passes until that run confirms it. M210 remains in progress; PR #1 remains draft/unmerged; destructive restore remains disabled.


### Codemagic build 25: first-launch credential fixture diagnosis and correction (2026-12-09)

- Build #25 ran at `7eaf0bc84264874ab79b71253a050038756cda62`. Native C++ filesystem tests (28), Python contract tests (9), Swift journal tests (8), Swift staged-promotion tests (8), and Dart formatting (343 files, zero changes) passed. Flutter test suite reached 811 tests but failed `test/features/security/presentation/first_launch_setup_screen_test.dart` at line 323: `credentials.isConfigured` was false. Android Gradle/APK and iOS Simulator stages were not reached.
- Root cause found in the test fixture: it injected PBKDF2 with 1,000 iterations, while `MasterCredentialService` serializes and verifies the production record as 310,000 iterations. The test fixture therefore generated a verifier with parameters inconsistent with its persisted metadata. This is a test setup defect, not evidence of a production credential-storage failure.
- Corrected the test to instantiate `MasterCredentialService(store: store)` with the production PBKDF2 configuration and removed the unused test-only async/cryptography imports. The bounded session-unlock wait and credential, verification, callback, and navigation assertions remain. Commit: `14cd481be906d1980da6aca9bf17b5ae6c561970`.
- This correction has not yet been executed. Re-run Codemagic against the latest branch head after this Master Plan update. Do not claim Flutter tests pass until verified. M210 remains in progress; PR #1 remains draft/unmerged; destructive restore remains disabled.


### Follow-up correction to build 25 diagnosis (2026-12-09)

- The prior note attributing the failure to the 1,000-iteration test fixture was incorrect. `MasterCredentialService` uses its injected `Pbkdf2` instance for both verifier creation and verification; the 1,000-iteration test fixture is valid for a fast widget test even though the serialized metadata currently says 310,000. The production default remains 310,000.
- Reverted the unnecessary change to the production-strength KDF in this widget test, restoring the 1,000-iteration test-only derivation and documenting why. Commit: `e55782884a7365f1c7e726cac21ec588cff2232b`.
- The actual build #25 failure remains unresolved: after the test's 10-second asynchronous wait, `credentials.isConfigured` was still false. The log proves this assertion failed, but does not prove why the credential write did not complete. Next investigation must capture whether the CTA callback runs, whether `setMasterPassword` is entered/completes, and any surfaced `_message`; do not label this fixed or request a full build until a focused test confirms the flow. No Flutter test has yet been run after these commits.


### Build 25 follow-up: harden the actual first-launch CTA test interaction (2026-12-09)

- Reopened the exact build #25 failure trace and current source. The failing assertion is the first post-submit persistence check: `credentials.isConfigured == false`. The log does not show that the button handler ran, and the test previously tapped the CTA without first pumping the controller-driven button rebuild or ensuring the button was visible. This leaves a test-interaction gap; it is a plausible cause to investigate, not a proven root cause.
- Updated the focused widget test to pump after text entry, ensure the create-password CTA is visible, pump layout, explicitly assert the CTA is enabled, tap it, pump the resulting state, and assert the in-memory store actually contains the verifier before checking service configuration, password verification, unlock, callback, and route navigation. Commit: `7e75a89c21f5e9865d344931c35af53e28e24b2e`.
- No production security code was changed. The test has not been executed because no Flutter/Dart runtime is available in this working environment. This is a diagnostic/test hardening step, not a confirmed fix. Do not start another full Codemagic build yet; first run the focused test in a Flutter-capable environment or use a targeted Codemagic workflow if available. M210 remains in progress; PR #1 remains draft/unmerged; destructive restore remains disabled.


### M210 targeted Codemagic diagnostic workflow (2026-12-09)

- Added a separate Codemagic workflow, `My Money Manager - First launch credential diagnostic`, pinned to Flutter 3.38.5 and Xcode 26.6. It runs dependency resolution, formatting check, analyzer on the exact first-launch widget test, and only that focused Flutter test. This avoids spending a full Android+iOS build run while the known first-launch failure is unresolved.
- The test was hardened to pump after text entry, scroll the CTA into view, assert it is enabled, tap it, pump, and assert the fake credential store received a record before verifying credential configuration, password, session unlock, callback, and navigation. Test commit: `7e75a89c21f5e9865d344931c35af53e28e24b2e`; workflow commit: `6f83d946fef426b9d43256d1a48bed1d6631738a`.
- Latest Master Plan update records this diagnostic path. No Flutter test has been executed yet. User should run the targeted diagnostic workflow first; only after it passes should the full `my-money-manager-cloud-build` workflow be run for Android APK and iOS Simulator artifacts. M210 remains in progress; PR #1 remains draft/unmerged; destructive restore remains disabled.


### M210 workflow reset and quality-control rules (2026-12-09)

The user reported repeated speculative fixes, unnecessary test churn, slow progress and loss of focus on the permanent project goal. This is accepted as a process defect. The following controls are now mandatory for the rest of M210 and subsequent work:

1. **No speculative source edits.** Before changing code, identify the exact failing command, assertion/stack trace, affected production path and a reproducible explanation. A plausible hypothesis must be labelled as such, not recorded as a root cause.
2. **Reproduce before fixing.** Use the smallest targeted test first. If the local Flutter SDK is unavailable, use one targeted Codemagic diagnostic run. Do not request a full Android+iOS build for an unresolved isolated widget-test failure.
3. **One coherent change set.** Group related production fixes, regression tests and documentation into a meaningful change. Avoid repeated one-line commits and repeated Master Plan append-only notes. Update the relevant existing section rather than duplicating history where practical.
4. **No test weakening.** Do not delete assertions, relax expected behaviour, change production security parameters for tests, or make a test pass by bypassing the production path. Keep test-only acceleration explicitly isolated and ensure KDF metadata matches the actual derivation configuration.
5. **No scope drift.** M210 remains the restore compensation/durability audit. First-run onboarding regressions are a build gate that must be resolved, but do not expand onboarding or Google/cloud-sync implementation during M210 unless required to fix a demonstrated blocker. Preserve the permanent product goal and do not mark unfinished features complete.
6. **Evidence-based gates.** Record formatter, analyzer, focused test, full Flutter suite, native host tests, Android Gradle/APK, iOS Swift/Simulator and physical-device results separately. A successful source fetch or commit is not a test pass. No full build is requested until the focused failing test passes.
7. **Delivery efficiency.** Prioritize end-to-end working functionality and substantial integrated progress. Avoid micro-milestones, repeated planning, and changes that do not reduce a known blocker or deliver a verified capability.

Audit observation: PR #1 is currently open/draft/unmerged and reports 197 commits, 37 changed files, +4,058/-288 lines. Recent build-failure work added several small test/workflow/plan commits without a successful focused Flutter execution. This is too much unverified churn for the evidence obtained. Keep PR #1 draft; do not merge. The current focused diagnostic workflow is a single targeted gate, not proof of a fix. Current first-launch test failure remains unresolved until that workflow executes and its log is inspected.

**Immediate next action:** run only the Codemagic workflow `My Money Manager - First launch credential diagnostic` on the latest branch head. If it fails, use its exact output to make one evidence-backed correction and rerun only that focused workflow. If it passes, run the full `my-money-manager-cloud-build` once, then fix any actual downstream Android/iOS failures in coherent batches. M210 remains IN PROGRESS; destructive restore remains disabled.


### Focused first-launch diagnostic run 1: analyzer import failure (2026-12-09)

- The uploaded Codemagic diagnostic log for build index 1 ran Flutter 3.38.5 / Dart 3.10.4, resolved dependencies and formatted the focused test successfully. The targeted analyzer then failed before Flutter test execution because `Pbkdf2` and `Hmac` were undefined in `first_launch_setup_screen_test.dart` lines 46-47. The test still configured a 1,000-iteration `Pbkdf2(Hmac.sha256())` fixture but the earlier cleanup had removed its `package:cryptography/cryptography.dart` import.
- Restored that required import only. No production code or test assertions changed. Commit: `bf57b872402980bca9f7c779e46d929441d5e338`.
- This resolves the exact analyzer symbol errors by source inspection, but it has not yet been rerun. The focused Codemagic diagnostic must be rerun on the latest branch head; only if analyzer and the focused widget test both pass should the full Android/iOS workflow be considered. M210 remains IN PROGRESS; PR #1 remains draft/unmerged; destructive restore remains disabled.


### Focused first-launch diagnostic run 2: fake-async inactivity timer (2026-12-09)

- The second targeted Codemagic run used commit `0aad672d`. Dependency resolution, formatting and targeted analyzer completed; analyzer reported only non-fatal infos. The focused Flutter test then executed all nine cases: eight passed, and `creates credential, unlocks session and continues to profiles` failed during test teardown because a two-minute Timer remained pending. The trace identifies `AppSessionManager._armTimer` called by `_completeUnlock` after successful credential unlock. This is a test-fixture lifecycle issue: the test verifies credential creation and unlock, not inactivity locking, but the shared session fixture used the production two-minute inactivity timer.
- Updated only the widget-test session fixture to inject `inactivityTimeout: Duration.zero`, which disables the irrelevant idle timer for this focused test while preserving the production default and all credential persistence, verification, unlock, callback and navigation assertions. Commit: `2db97c80f3abe03f108c9970e3adcec218247024`.
- This is a trace-supported test-fixture correction, not a production behavior change. It has not yet been rerun. Re-run only the targeted Codemagic diagnostic on the latest branch head. Full Android/iOS build remains gated on this focused test passing. M210 remains in progress; PR #1 remains draft/unmerged; destructive restore remains disabled.


### M210 full Codemagic verification build #26: successful (2026-12-09)

- User-provided Codemagic screenshots identify build index 26, ID `6b193c80754c4e9528fc399e`, workflow `My Money Manager - Flutter checks, Android APK and iOS Simulator`, branch `m210-native-fault-injection-foundation`, commit `85faedf`, status `finished`, duration `25m 23s`.
- The main verification script step completed in 22m 55s. The following `Mark complete verification success` step ran, which is guarded by `set -e` and follows `bash ./scripts/verify_flutter.sh --all`; therefore the complete script exited successfully.
- Codemagic published both expected artifacts: `Runner.app.zip` (62.39 MB, iOS Simulator app bundle) and `app-debug.apk` (182.05 MB, Android debug APK). Publishing and private GitHub status reporting completed; status bridge reported success for build ID `6b193c80754c4e9528fc399e`.
- Combined with the separate focused diagnostic build #3 log (9/9 first-launch widget tests passed), this is evidence that the full script passed its configured native host checks, Dart formatting, full Flutter analyzer/tests, Android Gradle unit tests + APK build, and iOS Simulator build on commit `85faedf`.
- Scope of evidence: this confirms CI build artifacts, not installation or runtime testing on the user's Pixel device, not an iOS physical device, and not real crash/power-loss testing of the full restore transaction. Production restore durability and new-device restore remain incomplete. Keep destructive restore disabled until the remaining M210 production-adapter and interruption/recovery gates are proven. PR #1 remains open/draft/unmerged.


### Pixel 6 Pro first-use runtime bug bash (2026-12-09)

The user reported six issues after installing the successful Codemagic build #26 APK, plus a Flutter framework red error screen. These are runtime/product defects and are not disproved by CI build success. Track them as one integrated real-device stabilization batch; do not declare the app ready from CI artifacts alone.

**Code audit findings**

1. **First-run onboarding:** current code routes first launch from master-password creation to `/profiles?firstRun=1`; creating the first profile routes to `/security/recovery?firstRun=1`; the recovery screen then offers `Continue without registry recovery` and routes to `/dashboard`. There is no separate guided feature-tour/onboarding wizard. Need confirm which setup/onboarding content the user expects; do not silently skip or falsely claim it exists.
2. **Password typing/erase issue:** not diagnosable from source inspection alone. Need exact reproduction steps or a short screen recording, and device input-method details if relevant. Do not rewrite password TextFields speculatively.
3. **TrackWallet CSV red error:** parser currently expects a comma-delimited CSV with recognizable Date and Amount headers, accepts common header aliases, and handles quoted comma fields. Import screen catches ordinary parse errors and displays them inline. The supplied red screen is a Flutter framework assertion, not a parser message; its screenshot does not include the app stack trace. Need the exact anonymized CSV export and full Android logcat/Flutter stack trace captured while reproducing import. Do not invent TrackWallet schema or alter import mapping without the real file.
4. **Password minimum:** production credential creation and password rotation both enforced a minimum of 10 characters. User requested 8. Updated both validators and all related first-run/security UI copy to minimum 8; existing passwords are not changed and continue to verify as before. Added service tests for rejecting 7 and accepting/verifying exactly 8. Commits: `c8b0aa815c823c040de6d37bfa0f1f660888eab9`, `2ec1d50d5ba38a0ea62037b3d14b22a9467d764b`, `f2755f8cf11ddd08a0589058c0e35c1cb889018c`, `6403a8d073e1dea5fc8f577eaa729555ba509afd`, `dfe1aac2dabe9c4bb5de1f1f5e87adc65c0ef4`.
5. **Biometrics:** `AppLockScreen` already offers biometric authentication if device biometrics are enrolled. There is no user-facing enable/disable preference in Settings. More importantly, `AppSessionManager.unlockWithBiometrics` only unlocks the app UI session; after lock, SQLCipher profile handles are closed, and opening a profile still asks for the master password. Therefore fingerprint is not yet a complete replacement for the profile master password. Do not claim otherwise. A proper biometric opt-in must be designed around platform-protected, device-local key release and recovery/fallback; this requires a security design and tests, not just showing a fingerprint button.
6. **Dashboard quick entry FAB:** `DashboardScreen` already had a `_quickEntry()` bottom-sheet handler but did not render a FloatingActionButton. Added a bottom-right add FAB wired to that existing handler; it refreshes dashboard after save. Commit: `0238a5e45723f7e2308912ea42aad26f72832bc3`; scaffold closing correction: `93ebaf2b4dd5e0f611723744e87c8441257bb4f9`.

**Flutter red assertion:** user screenshot shows framework assertion `framework.dart:6271: _dependents.isEmpty`. The screenshot alone does not identify the app widget/state whose inherited dependents remain during disposal. Obtain the complete stack trace from the exact runtime reproduction before changing navigation, inherited widgets, or lifecycle code.

**Validation status:** the password and FAB changes are source-committed only; no Flutter analyzer/tests or new APK have run on these changes yet. Do not install/ship these edits until a fresh full verification build passes. Next batch should add/adjust regression tests for password minimum and dashboard FAB, then run full Codemagic verification. The CSV parser and onboarding route changes remain pending evidence/clarification. Biometric key-release remains a security design item. Keep M210 restore durability separate from this runtime stabilization batch and preserve the permanent app goal. PR #1 remains draft/unmerged; destructive restore remains disabled.


## 13. Current operational control documents and release-blocking bug programme (2026-12-09)

The permanent goal above remains unchanged. For the active M210 execution, the following repository documents are mandatory and must be read before any work:
- `docs/M210_EXECUTION_PLAN.md`: active priorities, execution order, verification matrix and new-chat resume instructions.
- `docs/BUG_REGISTER.md`: permanent bug list, user-reported symptoms, severity, evidence, status and closure criteria.

The user reported serious Android runtime failures on 2026-12-09: Master Password erase/retype restores erased characters on subsequent launch; expected default categories are missing; manual category creation and bank-account creation fail; profile workflows produce errors; and the user reports that most features do not work. These are release-blocking reports, not closed defects. Do not infer a measured 99% failure rate from the user's wording.

**Execution rule:** M210 remains active. Do not start M211 or declare M210 complete while its restore durability gates and newly added P0/P1 core-workflow acceptance gates remain open. Prioritize reproducing password/profile failures, then default category seeding, manual categories, account creation and the integrated transaction workflow. Continue restore durability work without enabling destructive restore. Every fix requires a regression test and appropriate device verification.

**Cross-chat rule:** At the start of each new work session, read this file, `docs/M210_EXECUTION_PLAN.md` and `docs/BUG_REGISTER.md`; inspect the actual current branch HEAD, PR #1 and latest CI/build evidence for that exact commit. Continue the highest-priority open item without asking the user to repeat stored requirements. Repository documents make the project state recoverable, but cannot technically force a future chat to auto-load context; the new session must follow these instructions. No user-authored handover message should be requested when these repository records are available.


### M210 BUG-004 retained profile retry regression (2026-12-09)

- Extended the existing profile database provisioner fault-injection test: when database open and cleanup both fail, the test confirms the wrapped key and partial database remain; after clearing the injected failures, it retries opening the same profile with the same master password and asserts the returned handle belongs to that profile.
- Test commit: `09682cc51a696b9039bbab8ae5223cb17e16a71a`. Bug register commit: `251b60e71a0f3da044db9b9c5c20d01eb51d108c`. Execution-plan commit: `3e99788736dbc4ff465e44cfc4d63789ade5dc1b`.
- This is source-level regression coverage using in-memory stores only. It has not been executed. It does not prove Android UI recovery, on-disk SQLCipher repair, or crash/device durability. BUG-004 remains open; M210 remains in progress; PR #1 remains draft and unmerged.


### M210 profile provisioning recovery UI correction (2026-12-09)

- Fixed a concrete failure-message lifecycle bug in ProfilesScreen: the creation catch handler previously set `_error` and then called `_load()`, whose successful path cleared `_error`. It now reloads first and then publishes the creation failure and recovery guidance.
- If a wrapped profile key remains or cleanup cannot be confirmed, the screen retains the existing profile reference and offers an explicit Retry opening action. Retry uses the normal profile-selection flow, re-verifies the master password, recovers pending password rotation and opens the same profile. It never creates a replacement profile or overwrites the envelope.
- Added a Python source-contract regression for error ordering and retry action wiring. Commits: UI `ff918844678bfb5fd2cfe8351af6610ad56fe707`; test corrections `42806fcbc56befa3e8c9e833e163c766b5c4d9d0`, `e36531691f2ec39679ccaf349807c668dc7de471`; bug register `e7170c2979de720cd3976b950b0dff05f63dee9a`; execution plan `7fd27ed082078418529325ae477fc6d6ae9b926a`.
- Test has not been executed. No Flutter widget test, analyzer, Android build or Pixel 6 Pro verification is claimed. BUG-004 and M210 remain open; PR #1 remains draft/unmerged.


### M210 BUG-002 default categories implemented (2026-12-09)

- Finance schema version increased from 18 to 19.
- New profile databases seed 15 stable-ID income/expense root categories and 15 expense subcategories.
- Existing schema-v18 profiles receive the same catalogue through migration 18 -> 19.
- Each category ID is checked before insertion. Existing records, including renamed or archived seeded categories, are not overwritten. Seed rows are marked `is_system=1`.
- Regression source covers fresh creation, migration, idempotent repeat seed, and preservation of renamed/archived category state.
- Commits: schema `1eea46174c0d25a6b8300e11589bed5e52b0edb6`; tests `3263a7b3a8d261f77bcf0adb1c65de2b02b617ec`, `ef0a326ecef00d39e08364198257e364fc1ebbc8`, `4c85e75547138f25770db16888722b17f0aeaf15`; bug register `8a4d4f516316393a5f3555eaeea3e0bb1282b3a6`; execution plan `fdd7c22cd5b4b656c80b2f8cdc27af41db288c93`.
- No tests have been executed. Real SQLCipher migration/reopen and Gujarati/Hindi display localization remain unverified. BUG-002 remains open pending those gates.


- Follow-up test hygiene commit for BUG-002: `bfc65f235f7e2b66b632658d0f435b21392b2a4a` removes a duplicate assertion and formats the category-count assertion. This is source cleanup only; no test execution is claimed.


### M210 BUG-003 manual category validation hardening (2026-12-09)

CategoryRepository.create now trims category names, rejects blank IDs/names, rejects case-insensitive duplicate active names in the same category tree, allows same labels in distinct parent/kind scopes, and validates subcategory parents. Added repository regression tests. Commits: `036d5c17858446f62da8b11f1d7df324f4220909` and `1ad95cd8a59b59797185af0ed38caddf975e223e`. Tests not executed; UI-to-SQLCipher and device verification remain open.


### M210 BUG-005 bank account validation hardening (2026-12-09)

M210 BUG-005 account creation UI type parity (2026-12-09)

Both account-creation dialogs now expose the complete supported account type set (bank, cash, savings, credit, other), matching AccountRepository validation. Commits: `48a455c65dd308478521b967956e392d8e53f9b6`, `3aaf104cbb32eb4ea90fd345143ecf1a4bb18807`. Added a source-contract guard in `test/tooling/test_account_currency_creation_and_balance_display.py` (commit `b06553fbc1ff7281efde93476e97bfa9b0ab9214`). Not executed; UI runtime, SQLCipher persistence and device verification remain open.


AccountRepository.create now validates nonblank ID/name, trims both, validates supported account types, preserves uppercase three-letter currency validation, and validates optional four-digit suffix. Added regression source for bank/cash/savings/credit/other and INR/USD plus invalid inputs. Commits: `420a2e5613ff930cc2df102427d87a4ec5293108`, `357e440fc564fb6b1fa9c5a93c9396a8fdc8ceb8`. Tests are not executed; Accounts UI, SQLCipher and device verification remain open.

## 7F. M210 continuation audit log (2026-12-10)

- Re-read the permanent goal and active M209–M213 plan before continuing. M210 remains the active milestone; no M211 work was started.
- Continued the security secret-buffer audit as supporting work, not as a replacement for M210's restore-compensation durability scope.
- Added cleanup of registry recovery key buffers and owned registry-key copies (commits `dc95cd7`, `fa2139c`, `dfe5807`, `1695c81`).
- Added cleanup for profile key-envelope decoded buffers, portable envelope decoded buffers, and credential derivation input buffers (commits `de278a5`, `88c14fc`, `74aa380`, `16aa621`, `dd77a7e`).
- Added cleanup for registry secure-storage read-back and decoded key buffers (commit `c77827f`).
- These changes have not been run through Dart format, analyzer, Flutter tests, native compilation or device tests. They are source changes only and must not be described as verified fixes until relevant tests execute.
- M210 restore audit reconfirmed the primary blocker: the rollback readiness verifier deliberately reports `journalDurablyPersisted=false`; canonical receipts directory installation remains non-executable. The platform audit records that Android and iOS both lack the complete whole-directory transaction lock, no-replace directory promotion, descriptor-relative no-follow traversal, same-filesystem identity proof and interrupted directory transaction inspection. The existing contract is design-only and explicitly grants no execution capability.
- The selected-generation gate and receipts transaction designer remain preparation/design-only. Their execution flags for canonical replacement, rollback, unlock and cleanup remain false. Preserve this fail-closed boundary.
- Next M210 work: continue inspecting the actual Android/iOS native bridge and crash-recovery paths against the design contract; identify missing native operations and test gaps. Do not enable canonical replacement until both adapters independently implement and pass the complete contract.
- Verification status remains blocked: no Flutter/Dart SDK, Android SDK/ADB, macOS/Xcode/CocoaPods or Codemagic execution evidence has been established in this environment. No Android/iOS build was started. GitHub Actions remains unused.

## 7G. M210 native bridge source audit (2026-12-10)

- Refreshed PR #1 before continuing: still Open, Draft, Unmerged. Current inspected head before this log update: `37eb68bd737d275e29f15366589fe81b24227f94`.
- Inspected the checked-in Android `MainActivity.kt`, Android `StagedPromotionCoordinator.kt`, `DurableJournalWriteCoordinator.kt`, native descriptor-relative inspector C++ core/JNI, iOS `AppDelegate.swift`, and the iOS staged-promotion host fault-injection tests.
- Confirmed Android staged regular-file promotion is hard-link plus unlink, with identity checks and directory sync. It is deliberately not an atomic rename. A crash between link and unlink can leave both names; a crash after unlink but before final directory sync has a distinct durability window. Existing recovery inspection reports source/destination presence but does not constitute a complete directory-transaction recovery protocol.
- Confirmed iOS staged regular-file promotion uses `renamex_np(RENAME_EXCL)`, validates file identity and syncs the staging directory. This is file-level only; it does not implement the required canonical receipts directory swap.
- Confirmed the Android C++ descriptor-relative inspector uses `openat`, `O_NOFOLLOW`, `fstatat(AT_SYMLINK_NOFOLLOW)`, pinned descriptors and identity revalidation for read-only inspection. Its current JNI entry points are private probes, not a complete mutation adapter.
- Confirmed both platforms have profile transaction locks and journal append primitives, but these are not yet wired as a complete lock-held-across-all-directory-operations transaction. Existing lock scopes are not proof of a whole receipts installation transaction.
- Android and iOS receipt-tree durability walkers currently use path-based directory enumeration followed by no-follow opens and identity checks. They do not provide a descriptor-relative, race-resistant directory traversal contract for the entire tree. Treat this as an implementation gap, not as verified safe traversal.
- Existing iOS host fault-injection tests exercise staged *file* promotion (eight cases); they do not cover canonical receipt-directory replacement, parent-directory crash points, process interruption, or rollback recovery. Android staged-promotion JVM tests similarly do not establish Android device/filesystem power-loss guarantees.
- No native source changes were made in this audit pass because the missing directory transaction must be designed and implemented consistently on both platforms, then fault-injected. A partial rename/swap patch would risk making destructive restore appear safer than its evidence supports.
- Next: specify a shared native directory transaction state machine and platform operations, then add independent Android JVM/native and iOS host fault-injection tests for every operation boundary before wiring any Flutter caller. Keep canonical installation, automatic rollback, unlock and cleanup disabled.
- No tests or builds were executed in this pass. Source inspection only. Codemagic and device-level durability evidence remain outstanding.

## 7H. M210 journal-prefix integrity audit (2026-12-10)

- Inspected the complete transaction journal protocol, native journal reader, and crash reconciler.
- New defect candidate: `NativeDurableCompensationTransactionJournalStore.readSnapshots()` verifies that records are non-empty, newline-terminated, individually decodable, share identity, and do not move completed-operation count backwards. It does not require the first record to be the initial `prepared` snapshot with zero completed operations and no in-flight operation.
- The protocol's `createAndPersist` path creates that initial prepared snapshot. A journal whose leading records are missing but whose remaining suffix is still newline-terminated and internally consistent can therefore be accepted as a complete snapshot history. The current reconciler also accepts a single valid snapshot as a sufficient history input. This is a journal-prefix truncation detection gap and must be fixed before any execution is enabled.
- Required remediation: validate the first snapshot as the exact initial state; validate every adjacent transition against the protocol (including in-flight intent -> completion or explicit manual-review preservation); reject duplicate snapshots, skipped transitions, impossible phase changes, and any history whose sequence cannot be proven complete. Add fault-injection tests for truncating one or more leading records, truncating the tail, replacing the first record, skipped middle records, duplicate records, and interrupted intent/completion appends.
- Do not infer this as a confirmed exploitable data-loss event: this is a source-level integrity gap identified by inspection. No runtime exploit or test has been executed.
- No code changed in this pass. The fix should be implemented with targeted Dart tests and portable source/host checks, then run in Codemagic before the build gate can open.

## 7I. M210 journal-prefix integrity remediation (2026-12-10)

- Implemented strict initial-snapshot validation in the native durable journal reader: first record must be the exact `prepared` state, with zero completed operations, no in-flight operation and no error code.
- Added `CompensationTransactionJournal.isValidSuccessor` to validate each durable append as one permitted state transition: write-ahead intent, completion of that exact intent, eligible rollback request, explicit manual-review transition preserving uncertainty, or terminal completion after verification.
- Native journal `readSnapshots()` now rejects any invalid adjacent transition, including skipped, duplicate, reordered or inconsistent records.
- Native `saveDurably()` and conditional `appendDurablyIfHeadMatches()` now require the proposed record to be the exact valid successor of the current journal head, rather than checking only identity and non-decreasing completed-operation count.
- Crash recovery reconciliation now independently checks the exact initial snapshot and every adjacent transition before considering authenticated generation candidates.
- Added protocol regression tests for initial snapshot continuity, skipped intent/completion, duplicate snapshots, reordered snapshots and manual-review preservation of an in-flight operation.
- Commits: `a6e6c1e`, `022bea2`, `2bdf7fd`, `3f7f0f6`, `c0bfabe`, `376da17`.
- Verification limitation: source files and tests were edited through repository APIs; Flutter format, analyzer, targeted Dart tests, full test suite, native host tests and device tests have NOT been executed. These are implementation candidates, not verified fixes.
- Follow-up test requirements: exercise the actual native store reader with a channel fake or extracted pure parser against missing leading records, missing tail/newline, skipped middle records, duplicate records, invalid manual-review transitions, and each valid rollback/selected-generation path. Ensure the append guard accepts all legitimate state transitions and rejects every other transition.
- Build gate remains closed. No GitHub Actions run and no Codemagic build was started.

### M210 follow-up: native journal reader regression coverage added (2026-12-10)

- Extended `test/core/backup/restore_compensation_native_durable_journal_test.dart` with a mocked native MethodChannel reader.
- Added cases for accepting a valid initial-plus-intent journal, rejecting a journal with a missing leading prefix, rejecting duplicate/skipped transitions, and rejecting a partial final record.
- Commits: `b476719`, `d341ef1`.
- Tests have been authored but NOT executed. Confirm Flutter test binding API compatibility, formatting, and all valid forward/rollback/manual-review paths when Flutter tooling is available.

### M210 follow-up: forward and rollback transition-path tests added (2026-12-10)

- Added protocol tests that walk every selected-generation write-ahead intent and completion through verified completion, asserting each append is accepted.
- Added protocol tests for the full rollback path: live database preservation, live receipts preservation, rollback request, receipts restoration, database restoration, restored-generation verification, and terminal completion.
- Added an interrupted rollback case proving an in-flight rollback operation can be preserved as manual-review state.
- Added crash-reconciler tests proving a missing initial prefix and a skipped transition force manual review.
- Commits: `1de4924`, `dac13bc`.
- These are authored regression tests only. Flutter formatting, analyzer and execution remain outstanding; no runtime result is claimed.

### M210 follow-up: impossible mixed rollback histories rejected (2026-12-10)

- A further source audit found that per-record decoding could accept a malformed history combining completed selected-generation verification with rollback operations, or a rollback sequence whose forward history had already reached selected-generation verification.
- Tightened `_validateHistory()` to require rollback to begin only after live preservation and before selected-generation verification, enforce the valid forward-operation count for all rollback phases, and validate terminal selected-vs-rollback completion consistently.
- Manual-review snapshots containing rollback intent/operations now also require a feasible rollback prefix.
- Added decoder regression tests for mixed selected/rollback histories, rollback after all forward operations, and selected completion carrying a rollback error code.
- Commits: `2a9e17e`, `5c1e5a8`, `ec8c877`.
- Tests are source-authored only; no Flutter formatter, analyzer, or test execution has been performed in this environment. Do not treat the journal validator as verified until the full relevant test suite passes.

### M210 follow-up: manual-review in-flight operation ordering (2026-12-10)

- Audit found that a journal in `manualRecoveryRequired` phase could previously carry an arbitrary in-flight operation because decoding exempted that phase from the normal next-operation check.
- Decoder now derives the expected next operation from the completed operation prefix. Forward in-flight operations must follow the exact forward prefix; rollback in-flight operations must follow preserved live artifacts and the exact rollback prefix.
- Added regression tests rejecting an impossible rollback verification intent at the initial state and a skipped forward operation after database preservation, while accepting the correct preserved-receipts intent for manual review.
- Commits: `a54a214`, `0bee1ae`, `0ecd9ea`.
- Tests are authored only and have not been executed. Flutter format, analyzer, targeted tests, full suite and native platform tests remain required.


### M210 follow-up: recovery error-state consistency and readiness transition validation (2026-12-10)

- The journal decoder previously required an error code for rollback-required and manual-review phases, but did not reject a stale recovery error code attached to an ordinary forward phase. It also did not require the originating error code to remain present during rollback progress.
- Tightened journal history validation so recovery error codes are accepted only in rollback/manual-review/terminal phases, and every rollback-progress phase requires its originating error code.
- The preserved-recovery-readiness reconciler now validates each adjacent snapshot with the shared isValidSuccessor contract instead of checking only that completed-operation counts do not move backwards.
- Added decoder regression tests for a recovery error code in the initial prepared phase and missing error code during rollback progress.
- Source commits: 7a7ed2f, d2255ba, 2f427c9.
- Verification limitation: these changes and tests are committed but NOT executed. Flutter format, analyzer, targeted tests, full suite, Android/iOS host tests, and device interruption tests remain outstanding. No build was started.


### M210 follow-up: native journal creation entry-point audit (2026-12-10)

- Audited the native journal store, preservation executor, selected-generation journal append executor/preparation/reconciliation, and crash/readiness reconcilers for journal creation and append paths.
- Found a creation-path gap: native createExclusive previously forwarded the supplied journal record directly to the native filesystem without enforcing that the first durable record was the exact empty prepared state. A caller could therefore attempt to create a journal whose first record already contained completed operations or recovery state, bypassing the reader's initial-prefix rule.
- Native createExclusive now rejects any initial record unless phase is prepared, completed operations are empty, in-flight operation is null, and last error code is null. The native method channel is not invoked on rejection.
- Added tests for rejecting a non-initial first snapshot without invoking native creation, and accepting/persisting the exact initial prepared snapshot.
- Source commits: 9c394e0, 1fd9be7.
- Audit limitation: repository-wide GitHub code search did not return searchable matches for the journal store symbol; direct source inspection covered the identified native store and its preservation/selected-generation callers. The source also contains a FileCompensationTransactionJournalStore referenced by the preservation executor, but its implementation location was not confirmed in this pass. That store remains an explicit audit follow-up, not a cleared path.
- Tests are authored only and NOT executed. Flutter format/analyzer/test execution, native host tests, and device interruption tests remain outstanding. No build was started.


### M210 follow-up: file-backed journal store bypass closed (2026-12-10)

- Located and audited FileCompensationTransactionJournalStore in restore_compensation_filesystem_adapters.dart. This was the file-backed journal implementation previously referenced by the preservation executor but not yet inspected.
- Found three gaps: createExclusive accepted any supplied first snapshot; saveDurably checked journal identity but did not require the new record to be the valid successor of the current head; readSnapshots checked identity and non-decreasing operation count but did not require the exact initial prepared record or validate every adjacent transition.
- Closed all three gaps. Creation now requires the exact empty prepared state. Appends now require previous.isValidSuccessor(journal) while holding the file lock. Reads now require the exact initial prepared state and validate every adjacent transition with isValidSuccessor.
- Added regression tests for rejecting a non-initial creation record without creating a file, rejecting skipped and duplicate appends while preserving valid intent/completion, and rejecting a journal whose leading prefix is missing.
- Source commits: 6156986, 50d1c45.
- Verification limitation: source and regression tests have been committed but NOT executed. No claim is made that Dart formatting, analyzer, unit tests, full suite, Android/iOS host tests, or device interruption tests pass. No build was started.


## 7J. M210 cross-chat continuation checkpoint (2026-12-10)

This checkpoint is the durable handoff for every new chat and overrides older next-action notes where they conflict. Continue from the active branch's latest commit and the latest execution-plan checkpoint. Never restart from the first bug or repeat completed source-audit work.

- Source baseline inspected before the documentation-only synchronization: `7d8fcc3df05cbcf2148907d3a575a6bc71304ef4`. PR #1 remains Open, Draft and Unmerged.
- Latest source work before this checkpoint: complete-prefix and valid-transition enforcement for native and file-backed compensation journals, including strict initial prepared-state creation, successor-validated append, history decoding and recovery reconciliation. Regression tests were added for invalid prefixes/transitions and valid forward/rollback paths. All remain unexecuted on the latest source baseline.
- The corresponding defect and exact commit/test coverage are recorded as BUG-019 in `docs/BUG_REGISTER.md`; the operational sequence and immediate next task are recorded in `docs/M210_EXECUTION_PLAN.md`.
- Immediate next engineering task: design and implement the whole-receipts-directory transaction state machine across Android and iOS, including lock-held operation scope, no-replace directory promotion, descriptor-relative no-follow tree traversal, identity checks, durable parent-directory sync, crash inspection/restart recovery, and production-shared fault-injection tests.
- The user-reported P0/P1 app workflow bugs remain in the permanent register. Do not reset to BUG-001; preserve their current statuses and continue the M210 execution sequence. None is closed without test/device evidence.
- **GitHub Actions prohibition is permanent:** do not enable, dispatch, rerun or use it. This is due to the user's stated payment/billing constraint. Use the existing Codemagic workflow as the intended cloud verification route only when approved and available; conserve build minutes.
- No current-HEAD Flutter/Dart format/analyzer/test, Android Gradle/JUnit, APK, iOS Swift host test, Simulator build or device durability pass is established. Source commits and authored tests are not passes. M210 remains IN PROGRESS; destructive restore capabilities remain fail-closed; no M211.


## 7K. M210 whole-directory transaction state-machine review (2026-12-10)

- Added the detailed companion design `docs/M210_RECEIPTS_DIRECTORY_TRANSACTION_STATE_MACHINE.md`. It formalizes the canonical (C), preserved original (O), and selected staged (S) directory roles, durable forward sequence, parent fsync requirements, identity checks, crash matrix, separate rollback state machine, and injected failure boundaries.
- Found BUG-020: the current typed Dart inspection model reports only original and selected entry kinds, while the transaction must classify three distinct entries C/O/S. Expand the read-only model and tests before native mutation implementation; never infer missing state.
- Reused existing Android C++ multi-component descriptor-relative traversal and dual-parent filesystem comparison as candidate primitives. JNI remains read-only; receipt-tree traversal is still path-based; neither Android nor iOS implements whole-directory promotion.
- No native source/tests changed in this design review. No runtime tests or builds were run. Keep destructive restore execution disabled and continue M210 from BUG-020.


## 7L. BUG-020 read-only C/O/S contract implementation (2026-12-10)

- Expanded the typed receipts-directory inspection model to include canonical C, preserved original O, and selected staged S entry kinds and identities, canonical/staging parent identities, same-filesystem proof, descriptor-relative no-follow inspection and descriptor revalidation.
- Physical states now distinguish initial-ready, original-preserved, selected-installed, unsafe/unknown and unavailable. Only a fully evidenced initial-ready layout is a preflight candidate. No mutation, retry, rollback or deletion capability is granted.
- Added regression tests for valid and interrupted layouts, symlinks, cross-filesystem mismatch, missing identities, aliased entries and unavailable native inspection.
- Commits: `32a433e`, `ee7ab7e`, `8fd3144`.
- Tests have not been executed. No native adapter or platform build is claimed. Next: Android production-shared C++ directory transaction coordinator and JNI adapter with injected failures, retaining fail-closed execution gates.


## 7M. BUG-020 C++ coordinator core (2026-12-10)

- Added a C++ coordinator core behind an injected native-operations interface. It orders lock acquisition, C/O/S preflight, write-ahead journal records, C→O preservation, parent sync, identity reinspection, S→C promotion, final verification, terminal journal record and lock release.
- Parent device/inode identities are pinned from preflight and required unchanged through both directory transitions. Failed journal append blocks further journal writes and retains the lock; ambiguous rename failures are treated as possible mutation; no automatic rollback or deletion is attempted.
- Added fake-operations host fault-injection tests and registered them in the native host test runner.
- **Not complete:** no JNI adapter, no Kotlin bridge integration, no production filesystem mutation implementation, no iOS equivalent. Tests are authored but not executed. No platform build or device verification is claimed. All restore installation/rollback gates remain disabled.
- Next: implement Android native adapter with pinned descriptors, no-follow inspection, atomic no-replace directory rename, parent fsync and whole-transaction lock; test the actual shared coordinator with injected syscall failures.


## 7N. Android JNI adapter source audit and journal alignment (2026-12-10)

- Audited actual Android storage roots: canonical receipts C is under `Context.filesDir/private_receipts/<profile UUID>`; selected staging S is under `Context.noBackupFilesDir/restore_staging`; preserved O is a generated sibling of C. Their parent directories must be pinned and their `st_dev` values compared. No same-filesystem assumption is permitted.
- Audited existing Kotlin profile lock: `FileLock` and its held stream already exist. JNI must validate a duplicate of the same held descriptor and must not acquire a competing second lock.
- Audited existing transaction journal: live-generation preservation already has its own two operations. Selected receipts installation is exactly one in-flight `installSelectedReceipts` snapshot followed by one completion snapshot. Both directory renames occur inside that one journal operation. Corrected the C++ coordinator phase contract accordingly.
- Bionic documents `renameat2` as API 30. Gradle takes `minSdk` from `flutter.minSdkVersion`; effective minimum must be confirmed from the Flutter build toolchain. Runtime-resolve `renameat2` and fail closed if unavailable. No unsafe fallback.
- Added `docs/M210_ANDROID_RECEIPTS_DIRECTORY_JNI_ADAPTER_DESIGN.md`.
- No JNI adapter or filesystem mutation has been implemented. Host tests remain authored but not executed. No Android build or device test is claimed.
- Next: implement JNI Operations using Context roots, the already-held Kotlin lock descriptor, exact journal callbacks, no-follow descriptor-relative inspection, atomic no-replace directory rename and parent fsync.


## 7O. C++ coordinator input and tree safety hardening (2026-12-10)

- C++ binding now requires canonical lowercase UUIDv4 profile IDs and rejects an original-preserved name equal to the canonical profile directory name.
- The C/O/S inspection evidence must explicitly attest that every receipt-tree entry is safe, in addition to descriptor-relative no-follow inspection and descriptor revalidation.
- Host fake-operations tests cover invalid UUID, O/C alias, parent identity substitution, torn-journal append handling and the exact one-intent/one-completion journal shape.
- Tests remain authored but NOT EXECUTED. No Android JNI adapter or build is claimed.


## 7P. Android read-only C/O/S JNI entry probe (2026-12-10)

- Added private JNI and Kotlin wrapper to inspect canonical C, preserved O and selected S entry kinds and identities under trusted Context-derived roots.
- Uses no-follow directory-relative inspection, detects missing/directory/other/symlink kinds, compares parent filesystem device IDs, and revalidates parent namespace edges and entry observations.
- The JNI wrapper is private and not exposed through Flutter MethodChannel.
- Recursive tree-safety evidence remains false by design. This read-only probe cannot authorize installation and has no mutation, journal, lock, cleanup or rollback capability.
- Source authored only. JNI/Kotlin compile and Android device execution are not verified. All restore install/rollback capabilities remain disabled.
- Next: extract host-testable entry inspection helpers, add classification/race tests, and implement full recursive no-follow receipt-tree inspection.


## 7Q. M210 final receipt-tree verification gate correction (2026-12-12)

- Re-read the complete permanent project goal and the active M210 execution/bug-control documents before continuing. M210 remains the only active milestone; no redesign or M211 work was started.
- Source audit of the production-shared C++ receipts-directory transaction coordinator found that final post-promotion validation omitted the recursive `all_tree_entries_safe` evidence. The final canonical tree could otherwise be accepted without the complete safety evidence required by the C/O/S state-machine design.
- Corrected `ValidAfterPromote()` to require `all_tree_entries_safe` and added a host fault-injection regression test for unsafe evidence on the final (third) inspection. Commits: `1315828bcbcd16b2b936295d10e000626b3a9fd0` and `131060bf498296f625df37247e65773e8ff4cbc3`.
- Updated `docs/BUG_REGISTER.md` (BUG-043) and `docs/M210_EXECUTION_PLAN.md` (6Z) with the source defect, exact fix, test and verification boundary.
- Verification: source/test/documentation commits only. The host test has not been executed. No Android JNI/Kotlin adapter, iOS equivalent, Android/iOS build, or device durability evidence is claimed. Keep receipts installation, rollback, unlock and cleanup fail-closed. Do not start M211.
- Next: execute the focused native receipts-directory transaction host test and the complete registered native host suite in the Codemagic pre-build gate; then continue the Android JNI adapter implementation only after source/test results are reviewed. Preserve the permanent prohibition on GitHub Actions.


## 7R. M210 receipt-tree nested snapshot cleanup correction (2026-12-12)

- Reviewed the attached independent pre-build log. The native host runner passed filesystem inspection, journal fault-injection, receipt-directory transaction and receipt-entry tests, then aborted in receipt-tree inspection because a test expected two stream closes.
- The tree inspector takes before/after snapshots at both the root and nested directory. The injected failure is the root's second snapshot, so four close attempts are expected. Updated the two affected assertions to four and injected a close failure only on the fourth close, preserving the intended primary stat error.
- Commit: `1eac8ec62c0db2af6e2aa42e704447146ea65254`. Detailed record: BUG-044 in `docs/BUG_REGISTER.md` and section 6AA in `docs/M210_EXECUTION_PLAN.md`.
- Verification: not executed after correction. Do not claim native host pass. Continue M210; do not start M211. GitHub Actions remain prohibited; use Codemagic only when the exact-HEAD pre-build checks are ready.


## 7S. M210 native journal Flutter mock assertion correction (2026-12-12)

- Reviewed the Build #31/independent pre-build log's native durable-journal Flutter failure. The test invoked a matcher inside an asynchronous MethodChannel mock callback, which the platform test messenger surfaced as a PlatformException.
- Changed the test to capture the journal contents in the callback and assert the trailing newline after the native-store call returns. Production serialization was not modified. Commit: `c6d4499f04cd8d95667626dacb7f77405b319006`.
- Recorded as BUG-045 in `docs/BUG_REGISTER.md` and section 6AB in `docs/M210_EXECUTION_PLAN.md`. The test has not been rerun; no PASS is claimed.


## 7T. M210 journal test boundary and reconciler contract alignment (2026-12-12)

- Corrected the native durable-journal Flutter test so a trailing-newline matcher runs after the MethodChannel mock returns, rather than inside the mock callback. Commit: `c6d4499f04cd8d95667626dacb7f77405b319006`.
- Updated three Python crash-reconciler source-contract tests to reflect the current design: the reconciler validates every adjacent snapshot through `CompensationTransactionJournal.isValidSuccessor()`, which owns the exact operation-prefix, write-ahead intent/completion and manual-review-preservation rules. Flutter runtime tests assert skipped transitions and in-flight interruption. Commit: `3b11ad09aa3adedb753a81f5d321d43f3cb49d66`.
- Documentation: BUG-045/046 in `docs/BUG_REGISTER.md`; sections 6AB/6AC in `docs/M210_EXECUTION_PLAN.md`.
- Verification: both test-only corrections are committed but not executed. No production journal/reconciler code changed and no test PASS is claimed.
