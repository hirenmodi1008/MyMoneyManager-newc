> **GitHub Actions policy: permanently disabled for this project. Do not enable, trigger, or use GitHub Actions for builds or tests. Use Codemagic as the only intended cloud build and verification platform.**

## Current milestone: 209 (CI evidence pending)

The Milestone 209 preflight reviewed the pinned Flutter 3.38.5 GitHub Actions workflow and fixed a stale project-plan guard test so it follows the active rolling five-milestone plan. Bash syntax and workflow YAML checks pass; the full Python tooling suite passes (1,055 tests, zero failures). A real hosted Actions run has **not** been triggered or observed because the archive has no Git remote metadata and no GitHub connection/repository identity is available. The workflow supports manual `workflow_dispatch`; once the project is available in a GitHub repository, its owner can run it from the Actions tab. Flutter/Dart and platform builds remain unverified. See `docs/MILESTONE_209_HOSTED_CI_PREFLIGHT.md`.

## Permanent project control file

`PROJECT_MASTER_PLAN.md` is the permanent source of truth for the full product goal, all user requirements, the mandatory read-plan-work-test-fix workflow, and the active rolling five-milestone plan. Read it before starting every milestone. The active plan is Milestones 209–213.

## Latest milestone: 207

Audited integrated transaction, transfer, account balance, ledger settlement/reversal, budget, report, profile ownership and audit boundaries. Fixed a defensive currency-isolation defect in both account balance queries: transactions whose currency differs from the account are now excluded from its balance, while the read-only integrity audit continues to surface the mismatch for manual review. Added cross-module SQLite/source regression coverage. Full Python tooling suite: 1,049 passed, zero failed and zero ResourceWarnings. Flutter/Dart and Android/iOS builds remain unverified because the SDK/toolchains are unavailable. See `docs/MILESTONE_207_INTEGRATED_FINANCE_WORKFLOW_AUDIT.md`.

## Latest milestone: 208

Unified local Flutter validation and GitHub Actions through `scripts/verify_flutter.sh` with pinned Flutter 3.38.5, format/analyzer/test checks, Android debug and iOS simulator targets, and a fail-closed platform prerequisite check. The Android Gradle wrapper launcher/JAR can be generated from the pinned Flutter SDK template when missing. Full Python tooling suite: 1,055 passed, zero failed, zero ResourceWarnings. Flutter/Dart SDK installation was blocked by unavailable DNS to GitHub; Dart checks, Android/iOS builds and hosted CI were not run. This is not a release-ready build. See `docs/MILESTONE_208_PLATFORM_VALIDATION_RELEASE_GATE.md`.

## Latest milestone: 206

Hardened TrackWallet-style CSV import. Fixed a mixed-currency mapping defect so each row is validated against its own mapped account instead of the fallback account, and made amount parsing reject malformed Western/Indian comma grouping instead of silently changing amounts. Added Dart parser regression tests and Python source/SQLite contract coverage. Full Python tooling suite: 1,046 passed, zero ResourceWarnings. Flutter/Dart tests and platform builds remain unverified because the SDK is unavailable. No official TrackWallet CSV compatibility is claimed without a real sample. See `docs/MILESTONE_206_TRACKWALLET_IMPORT_HARDENING.md`.

## Latest milestone: 205

Connected the recovery UI to the two-phase, profile-bound live-generation preservation workflow. The user must type `PRESERVE CURRENT DATA <profile-id>`, acknowledge risk, and close all database sessions. The native durable journal records the database and receipt preservation operations, and the app verifies the exact five-snapshot history plus staged hashes. The recovery screen also discovers interrupted compensation journals read-only and marks them for manual review. Selected-generation installation, rollback, profile unlock and artifact cleanup remain disabled pending SDK, native build and device crash/power-loss validation. Full Python tooling suite: 1,040 passed with zero ResourceWarnings. See `docs/MILESTONE_205_BACKUP_RESTORE_COMPENSATION_LIFECYCLE.md`.

## Latest milestone: 204

Added a combined SQLite/source integration fixture for the ledger settlement lifecycle: create partial settlement, edit, reverse, and reconcile party aggregates, account balance impact, original/reversal transactions, timestamps and references. The fixture also injects controlled corruption and verifies the relevant audits detect it. This validates the audit SQL together, not the Dart mutation runtime or Android/iOS builds. See `docs/MILESTONE_204_LEDGER_LIFECYCLE_INTEGRATION_AUDIT.md`.

## Latest milestone: 203

The read-only financial integrity audit now reports orphan or mismatched
finance transactions carrying the reserved `ledger:<settlement-id>` reference
prefix. This closes the reverse-direction gap where a transaction could claim
a settlement reference without being that settlement's linked transaction.
Ordinary references and valid links are ignored; no financial data is changed.
See `docs/MILESTONE_203_ORPHAN_LEDGER_TRANSACTION_AUDIT.md`.

## Latest milestone: 200

Completed a source-level audit of the full application and corrected a
compatibility defect between configurable budget thresholds and their
persistent state table. Finance schema v18 now accepts thresholds from 1 to
100 and migrates existing v17 notification state without losing rows. The
audit also records confirmed gaps: Flutter/Dart builds remain unverified,
Light/Dark preference is not implemented, iOS WidgetKit parity is absent,
Bank SMS is manual paste/review, and restore execution remains safety-gated.
See `docs/MILESTONE_200_FULL_PROJECT_AUDIT_AND_SCHEMA_V18_FIX.md`.

## Latest milestone: 199

Notification diagnostics now compares the active profile's intended schedule
with the OS-reported pending list. It explicitly does not infer delivery from
absence. Saved history distinguishes plugin acceptance from OS pending-list
verification. See `docs/MILESTONE_199_NOTIFICATION_PENDING_STATUS.md`.

## Latest milestone: 198

Budget warning and upper alert thresholds can now be configured per encrypted
profile from Notification Settings. Defaults remain 80% and 100%, and the
warning must remain lower than the upper threshold. Schema v17 adds these
preferences with an additive v16 migration. Gujarati and Hindi labels are
included. See `docs/MILESTONE_198_CONFIGURABLE_BUDGET_THRESHOLDS.md`.

## Latest milestone: 197

Budget alerts now notify at 80% and 100% of an active period's limit when
notifications are enabled and OS permission is granted. Calculations are
currency- and category-scoped. Schema v16 stores per-profile deduplication
state, and already-pending alerts are retained without being repeatedly
rescheduled. Transaction entry, quick entry, imports, deletion, and budget
changes trigger reconciliation. See
`docs/MILESTONE_197_BUDGET_THRESHOLD_NOTIFICATIONS.md`.

## Latest milestone: 196

Recurring reminders now protect their linked account and category dependencies.
Accounts/categories cannot be archived while active reminders still use them.
Resuming a reminder revalidates its account, currency, and category. The
notification snapshot excludes invalid rules so stale pending OS notifications
are removed during normal reconciliation. No transaction is automatically
posted and financial balances are unchanged. See
`docs/MILESTONE_196_RECURRING_DEPENDENCY_NOTIFICATION_SAFETY.md`.

## Latest milestone: 195

Budget accounting is now currency-aware. Finance schema v15 adds a budget
currency with a backward-compatible INR default for existing budgets. Budget
spend, UI, reports and CSV/PDF exports use the selected currency, and budget
period dates respect the configured display format. The read-only integrity
audit checks currency codes. See
`docs/MILESTONE_195_CURRENCY_AWARE_BUDGETS.md`.

## Latest milestone: 194

Account history now distinguishes transfer-in and transfer-out from the
selected account's perspective, shows the counterparty account, uses the
configured display date format, and localizes labels in Gujarati and Hindi.
Dashboard recent transfers show both source and destination accounts.
936 Python source-contract tests pass; Dart and platform checks remain pending
until the Flutter SDK is available. See
`docs/MILESTONE_194_ACCOUNT_TRANSFER_BALANCE_HISTORY_INTEGRATION.md`.

## Latest milestone: 193

Removed a duplicate `LedgerRepository.overdueEntryAging` declaration that was
a Dart compile-time source defect. Added Dart and Python regression guards while
preserving the existing overdue filters and aging buckets. 930 Python
source-contract tests pass; Dart compilation remains unverified until the
Flutter SDK is available. See
`docs/MILESTONE_193_LEDGER_REPOSITORY_DUPLICATE_DECLARATION_FIX.md`.

## Latest milestone: 192

Recurring reminder advancement now preserves UTC/local DateTime mode and all
clock precision across daily, weekly, monthly and yearly calendar changes.
Month/year boundaries are clamped safely. Added Dart regression tests; execution
still awaits an available Flutter SDK. See
`docs/MILESTONE_192_RECURRING_CALENDAR_UTC_PRESERVATION.md`.

## Latest milestone: 191

Integrated Flutter CI now runs on separate Ubuntu and macOS hosted runners.
The workflow checks formatting, analyzes Dart, runs Flutter tests, builds an
Android debug APK, and builds an unsigned iOS simulator app. Build artifacts
are uploaded from successful runs. This workflow has been authored but not yet
triggered, so no hosted Flutter build result is claimed. Local Flutter/Dart
validation remains blocked in this workspace because the SDK is absent and
Google Storage DNS resolution fails. See
`docs/MILESTONE_191_INTEGRATED_FLUTTER_CI_AND_RELEASE_GATE.md`.

## Latest milestone: 172

TrackWallet-style CSV import now supports review-time mapping of CSV account
names to app accounts and explicit bank/cash-to-bank transfer rows using
From Account and To Account columns. Transfer imports validate distinct active
accounts and matching currency, and duplicate detection includes both sides
of the transfer. New rows remain one atomic batch. No undocumented official
TrackWallet CSV schema compatibility is claimed without a real sample. See
`docs/MILESTONE_172_TRACKWALLET_MULTI_ACCOUNT_TRANSFER_IMPORT.md`.

## Latest milestone: 171

TrackWallet-style CSV import now uses full-history, SQLite-side duplicate
lookups instead of a 5,000-row in-memory history page. New valid rows are
inserted with audit events in one atomic database transaction; a failed batch
rolls back all new rows. CSV files are bounded to 5,000 data rows. Invalid CSV
rows remain visible in the preview and are excluded from the confirmed valid
batch. This does not add transfer/multi-account mapping or claim TrackWallet
PDF transaction compatibility. See
`docs/MILESTONE_171_TRACKWALLET_IMPORT_ATOMIC_BATCH_AND_FULL_HISTORY_DUPLICATE_GUARD.md`.

## Latest milestone: 170

Reports now support monthly, yearly and custom inclusive date ranges, with
PDF, XLSX and CSV export from the same report-row snapshot. PDF font fallback
includes Gujarati and Devanagari font assets. XLSX uses inline strings and
numeric cells to avoid formula injection from user-controlled text. See
`docs/MILESTONE_170_REPORT_PDF_XLSX_AND_PERIOD_EXPORT.md`.

## Latest milestone: 165

Generic transaction editing and Bin deletion now refuse to mutate finance transactions linked to ledger settlements, including generated reversal transactions. The Bin also supports database-side search, deletion-time sorting, and the user's date display format. See `docs/MILESTONE_165_LEDGER_LINKED_TRANSACTION_MUTATION_GUARDS.md`.

## Latest milestone: 148

Hardened ledger settlement editing by validating the linked active finance transaction's kind, amount, account and currency before updates. Added settlement atomicity regression coverage for partial payments, edit/reversal, over-settlement, duplicate reversal protection and rollback scenarios. See `docs/MILESTONE_148_LEDGER_SETTLEMENT_ATOMICITY.md`.

## Latest milestone: 147

Added financial workflow regression tests for account balance parity, income/expense edits, soft delete/restore, transfers and monthly cashflow. The suite executes the exact Dart balance and cashflow SQL against SQLite fixtures and performs source-contract checks for mutation and ledger reversal behavior. See `docs/MILESTONE_147_FINANCIAL_WORKFLOW_REGRESSION_TESTS.md`.

## Latest milestone: 146

Added a read-only Financial Data Integrity audit screen. It checks ledger settlement totals and linked transactions, active transaction references, and budget configuration. Findings are shown for manual review; no records are automatically changed. See `docs/MILESTONE_146_FINANCIAL_DATA_INTEGRITY_AUDIT.md`.

## Latest milestone: 145

Dashboard and Reports now share canonical monthly financial aggregates. Dashboard account balances use a grouped SQL query that reconciles opening balances, income, expenses and transfers while excluding deleted transactions. See `docs/MILESTONE_145_FINANCIAL_SUMMARY_CONSISTENCY.md`.

## Latest milestone: 144

Transaction history filters now run in SQLite before pagination. Search, kind, account, category, date and amount filters therefore apply to the full database result set, not only the currently loaded rows. Older pages continue within the same filtered result. See `docs/MILESTONE_144_TRANSACTION_HISTORY_DATABASE_FILTERS.md`.

## Latest milestone: 143

Transaction history now loads in 200-row database keyset pages and can append older records without a fixed 5,000-row ceiling. Existing filters apply to loaded rows; unloaded rows become searchable after selecting **Load older transactions**. Global database-side filtering across every unloaded row remains future work. See `docs/MILESTONE_143_TRANSACTION_HISTORY_KEYSET_PAGINATION.md`.

# My Money Manager

Flutter application for Android and iOS.

## Latest milestone

Milestone 142: Full financial transaction editing. Income and expense
transactions can change active account/category links, and transfers can
change both active accounts. Currency, transaction-kind, category, and
transfer constraints are revalidated inside the database transaction. See
`docs/MILESTONE_142_TRANSACTION_FULL_FINANCIAL_EDIT.md`.


## Validation

Python source-contract tests are available under `test/tooling`. Dart/Flutter
tests, platform builds, and device crash testing remain pending.
\n\n## Restore compensation native capability probe\n\nA read-only Android/iOS method-channel probe reports native filesystem capability flags. Destructive replacement guarantees remain disabled until implemented and device-validated. See `docs/RESTORE_COMPENSATION_NATIVE_CAPABILITY_PROBE_MILESTONE.md`.\n\n\n## Restore compensation native safe file operations\n\nNative adapters now support app-private staged regular-file promotion without overwriting an existing destination. Android uses hard-link/unlink semantics (not atomic rename); iOS uses exclusive rename. Neither adapter touches canonical database or receipt paths. See `docs/RESTORE_COMPENSATION_NATIVE_SAFE_FILE_OPERATIONS_MILESTONE.md`.\n\n\n## Restore compensation crash-recovery inspection\n\nRead-only native inspection classifies source/destination presence after interrupted staging promotion. Every result requires manual review; name presence never authenticates file contents. See `docs/RESTORE_COMPENSATION_CRASH_RECOVERY_INSPECTION_MILESTONE.md`.\n\n\n## Restore compensation crash-recovery reconciliation\n\nA read-only reconciler cross-checks transaction journal history, native staging observations, and authenticated generation reports. It never authorizes execution, unlock, cleanup, or automatic retry. See `docs/RESTORE_COMPENSATION_CRASH_RECOVERY_RECONCILIATION_MILESTONE.md`.\n\n\n## Restore compensation explicit execution approval\n\nAdds profile-bound typed confirmation and rollback-readiness approval. Successful approval only permits starting the separate transaction protocol; it does not enable canonical mutation, unlock, or cleanup. A production rollback verifier and UI confirmation flow still need integration. See `docs/RESTORE_COMPENSATION_EXECUTION_APPROVAL_MILESTONE.md`.\n\n\n## Restore compensation rollback readiness verifier\n\nThe recovery screen now runs read-only SQLCipher/receipt authentication and database/receipt SHA-256 fingerprint checks. Approval remains blocked because durable transaction-journal fsync is not yet implemented. See `docs/RESTORE_COMPENSATION_ROLLBACK_READINESS_VERIFIER_MILESTONE.md`.\n\n\n## Native durable compensation transaction journal\n\nAndroid/iOS native exclusive-create, append, file/directory fsync, locking and bounded read primitives are available through `NativeDurableCompensationTransactionJournalStore`. Production execution wiring remains disabled until platform builds and device crash/power-loss validation pass. See `docs/RESTORE_COMPENSATION_NATIVE_DURABLE_JOURNAL_MILESTONE.md`.\n
Restore compensation journal preparation is composed in `restore_compensation_native_journal_preparation.dart`. It requires fresh profile-bound authorization and verifies native durable capabilities plus exact journal read-back. This is journal preparation only, not filesystem recovery execution or profile-unlock permission.


## Fresh-authorized native journal preparation coordinator

The fresh authorization gate is now composed with native durable journal
preparation. A stale marker, failed candidate authentication, or changed
explicit choice blocks journal creation. This coordinator still prepares only
the journal and does not execute filesystem recovery. The current recovery
screen does not yet construct the required generation comparison; see
`docs/RESTORE_COMPENSATION_FRESH_AUTHORIZED_JOURNAL_COORDINATOR_MILESTONE.md`.


## Recovery screen generation comparison and explicit choice

The recovery screen now exposes compensation-journal review, authenticates the
live and preserved-current database/receipt pairs, displays informational
count differences, and requires an explicit selection from authenticated
candidates. The selection is freshly reauthenticated before native durable
journal preparation. No transaction operations or canonical file changes are
performed. See
`docs/RESTORE_COMPENSATION_RECOVERY_SCREEN_GENERATION_CHOICE_UI_MILESTONE.md`.


## Transaction execution preflight and artifact preservation verification

After native journal preparation, the app now verifies the exact initial
journal snapshot and fingerprints both authenticated database/receipt
generations twice. The preflight is read-only and requires both candidates to
be authenticated. It does not start transaction operations or mutate files.
See `docs/RESTORE_COMPENSATION_TRANSACTION_PREFLIGHT_MILESTONE.md`.


## Two-phase restore compensation preservation authorization

Adds a digest-bound preservation plan and a phase-two gate requiring exact typed confirmation, risk acknowledgement, a closed database session, unchanged marker, and matching fresh preflight. The gate authorizes preservation review only; it does not copy, replace, install, unlock, or clean up files. Production UI wiring and a preservation executor remain disabled. See `docs/RESTORE_COMPENSATION_TWO_PHASE_PRESERVATION_MILESTONE.md`.


## Verified live generation preservation executor

Adds a core executor that copies the live database and a versioned receipt-tree bundle into app-private staging, uses native no-replace promotion, verifies hashes, journals both preservation operations, and rechecks source fingerprints. It does not install selected data, modify canonical paths, unlock profiles, or clean up artifacts. Production UI wiring and device validation remain pending. See `docs/RESTORE_COMPENSATION_LIVE_GENERATION_PRESERVATION_EXECUTOR_MILESTONE.md`.


## Preserved artifact authentication

Adds bounded parsing and extraction of the staged `MMMRCPT1` receipt bundle, verifies preserved database and bundle fingerprints, runs SQLCipher integrity/profile and per-receipt AES-GCM authentication, then rechecks fingerprints. It is read-only with respect to preserved artifacts and does not install, unlock, or clean up. See `docs/RESTORE_COMPENSATION_PRESERVED_ARTIFACT_AUTHENTICATOR_MILESTONE.md`.


## Preserved recovery readiness reconciliation

Adds a read-only gate reconciling the immutable preservation plan, preservation output receipt, cryptographic authentication report, and exact five-snapshot native journal history. A positive report is evidence only and cannot install, unlock, rollback, or delete artifacts. See `docs/RESTORE_COMPENSATION_PRESERVED_RECOVERY_READINESS_RECONCILIATION_MILESTONE.md`.


## Selected-generation installation safety gate

Adds a fail-closed gate requiring preserved-recovery readiness, explicit selected-generation binding, fresh cryptographic reauthentication, exact fingerprint equality, a closed database session, typed profile-bound confirmation, and risk acknowledgement. The receipt permits protocol preparation only and cannot install, rollback, unlock, or delete artifacts. See `docs/RESTORE_COMPENSATION_SELECTED_GENERATION_INSTALLATION_GATE_MILESTONE.md`.


## Selected-generation installation transaction protocol

Adds an immutable, digest-bound installation plan with a fixed receipt-install, database-install, and post-install-verification sequence. It validates the selected generation against fresh authentication and exact fingerprints, but performs no staging or canonical file mutation. See `docs/RESTORE_COMPENSATION_SELECTED_GENERATION_INSTALLATION_PROTOCOL_MILESTONE.md`.


## Selected-generation native staging adapter milestone

- Copies the selected database and a separately authenticated receipt archive into the native app-private staging directory.
- Verifies exact byte length and SHA-256 before and after each copy.
- Requires native bridge, file sync, and directory sync capabilities.
- Staging artifacts are evidence only. Canonical installation, promotion, rollback, unlock, and cleanup remain disabled.
- Receipt archive SHA-256 and length must come from the caller's independent authenticated archive verification; this adapter does not infer them from the receipt manifest.


## Canonical profile path resolver milestone

- Resolves the live database path using the existing SQLCipher profile factory and verifies it matches `p_<profile UUID>.db` in the configured database root.
- Resolves encrypted receipts using the existing `Documents/private_receipts/<profile UUID>` layout.
- Rejects missing, symlinked, special, or path-escaped canonical entries without creating, renaming, replacing, or deleting anything.
- Resolver currently requires the profile receipt directory to exist. Empty or missing receipt-directory recovery is not enabled.


## Selected-generation final integrity verification milestone

- Rechecks selected source database SHA-256 and byte length, and recomputes the selected receipt directory inventory/manifest.
- Rechecks staged database and staged receipt archive SHA-256 and byte lengths against authenticated expectations.
- Resolves canonical profile paths again and verifies staged artifacts remain isolated from canonical database/receipt locations.
- Produces a profile- and plan-bound evidence digest. This is read-only; installation, rollback, unlock, and cleanup remain disabled.
- Receipt archive digest/length must come from independent archive authentication. The directory manifest digest is not treated as an archive digest.


## Android home-screen Quick Entry widget

Android now has a compact launcher widget with Income, Expense, and Transfer
shortcuts. Each shortcut opens the matching existing transaction-entry screen
in the app. The widget does not write transactions or expose financial data.
See `docs/MILESTONE_121_ANDROID_HOME_SCREEN_QUICK_ENTRY_WIDGET.md`.


## Google Drive encrypted backup upload

The profile backup export screen now offers a user-initiated Google Drive upload.
It uploads the existing encrypted `.mmbak` archive using the narrow `drive.file`
OAuth scope. Google OAuth project configuration is required before the action
can be used. Automatic backup and Drive download/restore are not included yet.
See `docs/MILESTONE_122_GOOGLE_DRIVE_ENCRYPTED_BACKUP_UPLOAD.md`.


## Google Drive backup restore

The restore screen now lists this app's encrypted `.mmbak` files in Google Drive,
downloads the selected archive, and sends it through the same authentication and
staging checks as a locally selected backup. Final restore still requires explicit
confirmation and the existing recovery checks. See
`docs/MILESTONE_123_GOOGLE_DRIVE_BACKUP_LIST_DOWNLOAD_RESTORE.md`.


## Scheduled backup reminders

The encrypted backup export screen supports weekly or monthly local reminders at a selected time. These reminders prompt the user to create a backup manually; they do not create or upload backups in the background. See `docs/MILESTONE_124_SCHEDULED_BACKUP_REMINDERS.md`.


## Bank SMS import

Settings includes a user-paste bank SMS import flow. The parser suggests a debit or credit and amount, then opens the existing transaction form for account/category selection and explicit confirmation. It does not read the inbox or request SMS permissions. See `docs/MILESTONE_125_BANK_SMS_TRANSACTION_IMPORT.md`.


## TrackWallet CSV import

Settings provides a CSV transaction import flow with preview, destination-account selection, explicit confirmation, category-name matching, and duplicate checks. This phase imports income and expense rows only. It does not claim to parse TrackWallet PDF exports. The actual TrackWallet Android listing describes PDF export, and exact CSV compatibility requires a sample export. See `docs/MILESTONE_126_TRACKWALLET_CSV_IMPORT.md` and `docs/trackwallet_import_template.csv`.


## Dashboard monthly cash-flow overview (Milestone 141)

The dashboard now supports reviewing income, expense, and net cash flow by
calendar month. Previous/next month navigation is available, future months are
blocked, and net cash flow is calculated separately per currency. Account
balances remain current balances, and transfers are excluded from cash-flow
totals. See `docs/MILESTONE_141_DASHBOARD_MONTHLY_CASHFLOW_OVERVIEW.md`.


## Full financial transaction editing (Milestone 142)

The transaction editor can now correct account/category associations for
income and expense, and source/destination accounts for transfers. Transaction
kind and currency remain fixed. All edits are validated and audited in one
database transaction.

## Latest milestone: 149
- Ledger reversal now blocks when the linked finance transaction is soft-deleted, preventing a false account-balance movement.
- Added currency-separated balance reconciliation and regression coverage.
- See `docs/MILESTONE_149_LEDGER_ACCOUNT_RECONCILIATION.md`.

## Latest milestone: 150
- Settlement edits and reversals now block if another ledger settlement references the same finance transaction.
- This protects the one-settlement-to-one-finance-transaction relationship without an unsafe uniqueness migration over potentially existing data.
- See `docs/MILESTONE_150_LEDGER_SETTLEMENT_REFERENCE_INTEGRITY.md`.

## Latest milestone: 151
- Financial Integrity Audit now reports duplicate ledger-settlement references to the same finance transaction, including active and reversed rows.
- The audit is read-only and does not automatically repair existing records.
- See `docs/MILESTONE_151_FINANCIAL_INTEGRITY_AUDIT_DUPLICATE_LINKS.md`.

## Latest milestone: 152
- Financial Integrity Audit now verifies reversal transaction existence, uniqueness, active status, amount, account, currency, kind and absence of transfer/category fields.
- It also detects active settlements that unexpectedly have a reversal transaction.
- The audit is read-only; see `docs/MILESTONE_152_REVERSED_SETTLEMENT_AUDIT.md`.


## Latest milestone: 153
- Financial Integrity Audit now checks the original finance transaction linked to every reversed ledger settlement.
- It detects missing/dangling links, soft-deleted originals, and amount, account, currency or transaction-kind mismatches.
- The audit remains read-only; see `docs/MILESTONE_153_REVERSED_SETTLEMENT_ORIGINAL_TRANSACTION_AUDIT.md`.

## Latest milestone: 154
- Financial Integrity Audit now detects reversal transactions reused as another settlement's original transaction.
- It also reports orphaned `ledger-reversal:` transaction references that do not point to an existing settlement.
- The audit is read-only; see `docs/MILESTONE_154_REVERSAL_REFERENCE_INTEGRITY_AUDIT.md`.


## Milestone 155: Ledger settlement amount bounds audit

Added two read-only Financial Integrity Audit findings: active settlements whose combined amount exceeds the ledger entry total, and stored settled amounts outside the entry's valid range. Added SQLite fixture tests for both conditions.


## Latest milestone: 156
- Financial Integrity Audit now flags individual settlement amounts that are non-positive or exceed their parent ledger entry, including reversed rows.
- It also detects orphan settlement rows whose ledger entry is missing.
- Both checks are read-only; see `docs/MILESTONE_156_LEDGER_SETTLEMENT_ROW_INTEGRITY.md`.

## Recent milestone

- **Milestone 166:** Added a persistent device-level English/Gujarati/Hindi
  language preference, Flutter locale delegates, and the first translated
  dashboard, settings, and account-management screens. This is a phased
  localization rollout; other feature screens still require translation.
  See `docs/MILESTONE_166_APP_LANGUAGE_FOUNDATION_AND_CORE_SCREEN_LOCALIZATION.md`.

## Latest milestone: 167
- Continued the English/Gujarati/Hindi localization rollout across transaction entry, transaction history and filters, category management, and primary party-ledger summaries/actions.
- Added Gujarati and Hindi catalogue strings while preserving English fallback and leaving user-created names, notes, stored dates, and financial values unchanged.
- Python tooling suite: 812 tests passed. Flutter/Dart formatting, analyzer, widget tests, and Android/iOS builds remain unverified because the SDKs are unavailable in the environment.
- See `docs/MILESTONE_167_TRANSACTION_CATEGORY_LEDGER_LOCALIZATION.md`.


## Latest milestone: 168
- Localized Reports, Budgets, Recurring & Reminders, Notification Settings, and TrackWallet CSV Import in English, Gujarati, and Hindi.
- Preserved CSV-only import limitation, reminder-only behavior, and separation between device permission and profile notification preferences.
- No financial records or database schema changed. See `docs/MILESTONE_168_FINANCE_FEATURE_LOCALIZATION.md`.

## Latest milestone: 169
- Budget cards now distinguish normal usage, approaching the limit at 80%+, and overspending in both Budgets and Reports.
- The 80% threshold is an in-app visual indicator only; no notifications or automatic transactions are created.
- Monthly report CSV export now includes the month-by-month income/expense trend rows and loaded budget limit, spent, and remaining values.
- Budget export rows are labeled INR because the current budget schema has no currency field and the budget UI is INR-denominated. User-entered names retain CSV formula-injection protection.
- No schema or financial records changed. PDF/XLSX export and budget push notifications remain future work.
- See `docs/MILESTONE_169_BUDGET_THRESHOLD_INSIGHTS_AND_REPORT_CSV_EXPANSION.md`.


## Latest milestone: 173
- Improved conservative pasted bank SMS parsing by prioritizing transaction-linked amounts, rejecting more non-transaction message types, and extracting possible account suffix and UTR/reference details.
- UTR/reference is passed into the editable transaction entry form and persisted only after user confirmation. Existing non-deleted transactions with the same normalized reference are rejected to reduce duplicate imports.
- The app still does not read the SMS inbox or request SMS permissions. Account suffix and all parsed details remain user-verified suggestions.
- Python tooling suite: 844 tests passed. Flutter/Dart analyzer, widget tests, Android/iOS builds, and real-device SMS sample testing remain pending.
- See `docs/MILESTONE_173_BANK_SMS_REVIEW_AND_REFERENCE_DUPLICATE_GUARD.md`.


## Latest milestone: 174
- Finance schema v14 adds optional four-digit account suffix metadata. Schema v15 adds a budget currency code with an additive migration that defaults existing budgets to INR. Full bank account numbers are not stored.
- Bank SMS import now suggests an app account only when the parsed suffix matches exactly one active account. The user must confirm the account; ambiguous or unmatched suffixes do not silently select one.
- Bank SMS parsing suggests a local transaction date/time only when both are explicitly present in supported numeric or named-month formats. Missing or invalid timestamps are not invented and remain editable in the normal transaction form.
- Python tooling suite: 848 tests passed. Flutter parser tests were added but not run because Flutter/Dart SDK is unavailable. Android/iOS builds and real-device SMS validation remain pending.
- See `docs/MILESTONE_174_BANK_SMS_ACCOUNT_MAPPING_AND_TIMESTAMP_SUGGESTIONS.md`.


## Latest milestone: 175
- Bank SMS import now supports batches of up to 50 pasted messages, each separated by a blank line, with a per-message review card.
- Each row requires its own active-account mapping, supports an optional income/expense category, and keeps date/time editable before save.
- Existing and within-batch bank-reference duplicates, plus repeated identical pasted messages, are excluded from the selected batch. Unrecognized SMS messages are shown in an in-session skipped-message report.
- Selected rows are inserted with `TransactionRepository.createMany`. Successful import summaries are written to the existing profile-scoped audit log in the same database transaction, and recent successful batches are displayed in the import screen, including manually unselected counts.
- Raw SMS content is not persisted in import history. The app still does not read the inbox or request SMS permissions.
- Python tooling suite: 856 tests passed. Flutter/Dart analyzer and tests, Android/iOS builds, and device testing remain pending.
- See `docs/MILESTONE_175_BULK_BANK_SMS_REVIEW_QUEUE_AND_ATOMIC_HISTORY.md`.


## Latest milestone: 176
- Bank SMS review rows now allow manual correction of amount, income/expense type, merchant/counterparty, and bank reference before saving. The saved transaction uses the corrected values, while the original SMS remains visible for comparison.
- Invalid amounts block the whole selected batch before database writes. Changing transaction type clears the category selection, and duplicate references introduced by manual edits are rejected within the selected batch. The repository still checks references against existing transaction history.
- Gujarati and Hindi labels were added for the correction fields. The importer remains manual paste-and-review and does not read the SMS inbox or infer transfers.
- Python tooling suite: 858 tests passed. Flutter/Dart formatting, analyzer and tests, Android/iOS builds, and real-device UI testing remain pending because the SDK/build environment is unavailable.
- See `docs/MILESTONE_176_BANK_SMS_MANUAL_CORRECTION_BEFORE_IMPORT.md`.

### Milestone 177: Bank SMS failed-attempt history

- Recent Bank SMS history now lists successful and failed import attempts.
- Failed imports are recorded only after the atomic transaction batch has rolled back. The separate audit row stores aggregate counts and a generic failure code, never raw SMS text, amount, merchant, reference, account suffix, or exception text.
- Failed entries explicitly indicate that no transactions were saved. If the separate history write also fails, the import error is still shown and no history guarantee is made.
- Verification: 860 Python tooling tests passed. Flutter/Dart analysis, Flutter tests, platform builds, and device tests remain unverified because the SDK/toolchains were unavailable.
- See `MILESTONE_177_BANK_SMS_FAILED_ATTEMPT_HISTORY.md` for details.


## Latest milestone: 177
- Recent Bank SMS import history now includes failed attempts as well as successful batches. Failed-attempt records are written only after the transaction batch rolls back and contain aggregate counts plus a generic failure code. They exclude SMS text and financial details.
- The history UI distinguishes successful and failed attempts. If writing the separate failure-history record also fails, the original import failure is preserved and no history guarantee is made.
- Python tooling suite: 860 tests passed. Flutter/Dart formatting, analyzer, Flutter tests, Android/iOS builds, and device testing remain pending because Flutter/Dart are unavailable.
- See `MILESTONE_177_BANK_SMS_FAILED_ATTEMPT_HISTORY.md`.

### Milestone 178: Bank SMS parser feedback

Bank SMS parsing now exposes stable rejection reason codes and the review screen explains why an SMS was skipped. Generic wording coverage includes debit/debit-transaction/withdrawal and credit/credit-transaction/deposit variants. This is not a bank-by-bank certification: ambiguous messages continue to be skipped, and users must review every detected transaction before saving. No inbox access or automatic SMS import was introduced. See `docs/MILESTONE_178_BANK_SMS_PARSER_REJECTION_REASONS_AND_TEMPLATE_COVERAGE.md`.


## Latest milestone: 179
- Transaction history and transaction details now display each transaction's own validated currency code instead of always showing INR.
- Advanced transaction-history filters now include currency. Minimum/maximum amount filters are enabled only for one selected currency, and the repository rejects amount bounds combined with an all-currency query so unlike currencies are never compared as if they shared a unit.
- This is not FX conversion and does not change stored values. Other screens still require a broader currency-display audit; the current storage model also retains its existing two-decimal minor-unit assumption.
- Python tooling suite: 867 tests passed. Flutter/Dart formatting, analysis, Flutter tests, Android/iOS builds, and real-device testing remain unverified.
- See `docs/MILESTONE_179_TRANSACTION_HISTORY_CURRENCY_SAFE_FILTERS_AND_DISPLAY.md`.


## Latest milestone: 180
- Core account creation now supports a three-letter uppercase currency code (shape validation only) (INR by default).
- Account cards show currency-aware opening/current balance labels, and account transaction history displays each row's currency code.
- Gujarati and Hindi currency labels were added. Existing account currency is not editable, and no historical values are rewritten.
- This milestone does not implement FX conversion, currency-specific minor-unit scales, cross-currency aggregation, or a complete currency pass across transaction entry, reports, budgets, dashboard and exports.
- Python tooling suite: 871 tests passed. Flutter/Dart formatting, analysis, Flutter tests, Android/iOS builds and device tests remain unverified.
- See `docs/MILESTONE_180_ACCOUNT_CURRENCY_CREATION_AND_BALANCE_DISPLAY.md`.


## Latest milestone: 181
- Full transaction entry now uses the selected source account's currency code in the amount field and transaction record.
- Transfer destination choices in full entry and Quick Entry are restricted to the source account's currency. Source-account changes refresh eligible destinations.
- Add Account from the full transaction entry form defaults to the currently selected account currency.
- The repository remains the final guard: transaction currency must match the source account, and transfers must use matching source/destination currencies. No FX conversion is attempted.
- No database schema or historical transaction changes were made.
- Python tooling suite: 876 tests passed. Flutter/Dart formatting, analysis, Flutter tests, Android/iOS builds and device tests remain unverified.
- See `docs/MILESTONE_181_TRANSACTION_ENTRY_AND_TRANSFER_CURRENCY_GUARDS.md`.
\n\n## Milestone 182\nDashboard now shows active account balances individually, keeps aggregate balances grouped by currency, and formats recent transactions using their saved currency code. See `docs/MILESTONE_182_DASHBOARD_ACCOUNT_BALANCES_CURRENCY_CONSISTENCY.md`.\n\n\n## Milestone 183\nAccount cards expose balance reconciliation components, and Reports includes date-range account activity by currency with separate transfer-in/out values and export rows. See `docs/MILESTONE_183_ACCOUNT_RECONCILIATION_AND_ACCOUNT_ACTIVITY_REPORTS.md`.\n\n\n## Milestone 184\nTransaction history supports multi-select, select-visible, selection clearing, and atomic bulk soft-delete to Bin with ledger-settlement protection. See `docs/MILESTONE_184_TRANSACTION_HISTORY_BULK_ACTIONS.md`.\n\n\n## Milestone 185\nTransaction History adds atomic bulk category assignment for same-kind income/expense rows, selected-row CSV export, and confirmed transaction duplication with bank references excluded. See `docs/MILESTONE_185_TRANSACTION_HISTORY_CATEGORY_EXPORT_DUPLICATE.md`.\n\n\n## Milestone 186\nLedger entry creation now supports currencies available in active profile accounts, and ledger summary, statement and settlement amounts explicitly display their currency codes. See `docs/MILESTONE_186_LEDGER_MULTI_CURRENCY_ENTRY_AND_DISPLAY.md`.\n
## Milestone 187
Added a read-only Ledger reconciliation audit and reproducible Flutter/Dart setup scripts. Flutter 3.38.5 is pinned in `.flutter-version`; run `scripts/setup_flutter.sh` then `scripts/verify_flutter.sh`. GitHub Actions CI runs formatting, analysis, tests and an Android debug build. See `docs/MILESTONE_187_LEDGER_RECONCILIATION_AND_FLUTTER_SDK.md`.

## Milestone 188
Added Customer/Supplier outstanding reports by party and currency, account-wise completed settlement reports, and CSV export. Reversed settlements are excluded from account movement totals. See `docs/MILESTONE_188_CUSTOMER_SUPPLIER_ACCOUNT_LEDGER_REPORTS.md`.

## Milestone 189
Added due-date-based Ledger aging for outstanding receivables/payables in 1–30, 31–60, 61–90 and 90+ day buckets, with CSV export. Entries without due dates are not assigned an assumed date. See `docs/MILESTONE_189_LEDGER_OVERDUE_AGING_REPORTS.md`.

## Milestone 190
Integrated outstanding ledger due dates into profile-scoped local notifications. Ledger due reminders share the existing reminder switch and lead-time setting, use generic lock-screen text, and refresh after ledger create/settlement changes. Customer/Supplier statement PDF/CSV export from the previous baseline is retained. See `docs/MILESTONE_190_LEDGER_DUE_DATE_NOTIFICATIONS_AND_STATEMENTS.md`.


## Milestone 201

Milestone 201 adds a persisted device-level System/Light/Dark appearance preference and clipboard-assisted bank SMS entry while retaining explicit review-before-save. See `docs/MILESTONE_201_APPEARANCE_AND_REVIEWED_SMS_IMPORT.md` for scope and validation limits.

## Milestone 202

Milestone 202 adds restore execution security regression coverage for transient
key-buffer zeroization, session-close failure handling, production restore
composition, explicit rollback confirmation, and the still-closed native durable
journal approval gate. It does not enable advanced compensation execution.
See `docs/MILESTONE_202_RESTORE_EXECUTION_SECURITY_REGRESSION.md`.
