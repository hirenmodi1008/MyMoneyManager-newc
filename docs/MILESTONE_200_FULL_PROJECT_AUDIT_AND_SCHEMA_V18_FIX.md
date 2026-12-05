# Milestone 200: Full project audit and budget-threshold schema correction

## Purpose

This is a source-level project audit and a compatibility correction. It is not a
claim that the application is feature-complete, production-ready, or device-tested.

## Critical finding corrected

Milestone 198 introduced configurable warning/upper budget percentages, but the
`budget_notification_state.threshold_percent` database constraint still only
accepted 80 and 100. A configured 70%, 90%, or other custom threshold could
therefore fail when the app tried to persist its notification state.

### Correction

- Finance schema version is now 18.
- Fresh databases accept integer thresholds from 1 through 100.
- The v17-to-v18 migration rebuilds `budget_notification_state` with the wider
  constraint.
- Existing rows, IDs, timestamps, uniqueness, and budget foreign-key relation
  are copied to the rebuilt table.
- Existing v17 80% and 100% rows remain intact.
- Duplicate `(budget_id, period_start, threshold_percent)` rows remain blocked.
- Values outside 1..100 remain blocked.
- No transaction, budget amount, account balance, or other financial record is
  modified by this migration.

## Source inventory: implemented or present

These capabilities have application source, data-layer code, and/or registered
routes in this checkout. Their presence is not equivalent to completed
Android/iOS build or device verification.

- Dashboard, transaction entry/history/bin, income/expense/transfer model,
  accounts, categories, account balance and cashflow logic.
- Customer/company ledger, settlements, settlement reversals, due-date and
  overdue aging reports.
- Budgets, currency-scoped spend, configurable thresholds and local alerts.
- Recurring rules and notification scheduling/reconciliation.
- Reports and PDF/CSV/XLSX export services.
- TrackWallet-style CSV import with preview/review and duplicate controls.
- Bank SMS parser and manual paste/review import flow.
- Profile separation, SQLCipher database factory, secure key and credential
  services, biometric authentication, encrypted attachments.
- Backup export, restore/recovery screens, encrypted backup containers and
  Google Drive backup service.
- Gujarati/Hindi/English localization infrastructure and language preference.
- User-selectable date display format with independent timestamp storage.
- Android native Quick Entry home-screen widget.

## Confirmed gaps or release blockers

1. **Flutter/Dart validation is blocked in this workspace.** Neither executable
   is on PATH. Dart formatting, analyzer, Flutter tests, Android APK build,
   iOS simulator build, and real-device tests have not been executed here.
   The GitHub Actions workflow exists but has not been triggered from this
   workspace; no remote CI success is claimed.
2. **Light/dark appearance is not user-configurable yet.** The app currently
   declares `themeMode: ThemeMode.system`; Settings has language and date
   preferences but no persisted Light/Dark/System appearance selector.
3. **Home-screen widget parity is incomplete.** The Android Quick Entry widget
   provider and resources exist. No iOS WidgetKit extension exists in this
   project tree.
4. **Bank SMS import is manual paste/review, not automatic inbox detection.**
   The screen accepts pasted SMS batches. Android manifest does not declare
   READ_SMS or RECEIVE_SMS permissions. No automatic SMS inbox reader is
   claimed. iOS does not expose general SMS inbox reading to third-party apps.
5. **Restore compensation execution remains gated.** The native durable journal
   implementation is not injected into the production recovery execution
   flow; rollback readiness remains false and execution approval remains
   blocked. Do not treat the current recovery UI or preparation primitives as
   proof of safe canonical database/receipt replacement.
6. **TrackWallet compatibility has limits.** CSV preview/import exists, but
   exact compatibility with every official export format has not been proven
   against a supplied real export sample. PDF support is a candidate review
   flow, not a claim of fully automatic PDF transaction import.
7. **Platform and lifecycle behavior remains unverified.** Native Kotlin/Swift
   source is present, but compilation, Android/iOS backup/restore lifecycle,
   notifications after reboot, permission flows, biometric prompts, and
   Quick Entry widget behavior require real platform builds and device tests.

## Recommended remaining work

- Enable a real Flutter SDK runner and execute format, analyzer, Dart tests,
  Android build, iOS simulator build, and device smoke tests.
- Implement persisted System/Light/Dark appearance preference.
- Decide and implement iOS WidgetKit Quick Entry parity if required.
- Keep Bank SMS as an explicit user-reviewed import unless a compliant,
  platform-supported acquisition design is chosen.
- Complete restore transaction execution only after native journal wiring,
  rollback verification, crash/power-loss tests, and device validation.
- Validate import compatibility with real TrackWallet CSV/PDF samples.
- Run end-to-end tests across profile isolation, backup/restore, financial
  mutations, notifications, localization, and date preferences.

## Verification performed in this milestone

- Python tooling suite: 1,016 tests passed.
- Added Dart migration regression coverage for v17-to-v18 and current-schema
  no-op behavior. Dart test execution remains pending because the SDK is absent.
- SQLite migration simulation preserved existing 80/100 rows, accepted 70/90,
  rejected duplicate/out-of-range values, and passed `PRAGMA foreign_key_check`.
- ZIP archive integrity verified after packaging.
