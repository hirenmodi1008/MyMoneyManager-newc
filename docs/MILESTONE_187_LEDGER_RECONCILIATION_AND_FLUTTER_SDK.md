# Milestone 187: Ledger reconciliation audit and Flutter SDK setup

## Ledger reconciliation audit
- Adds `LedgerRepository.reconciliationFindings()`, a read-only audit scoped to the active profile database.
- Checks settlement-to-transaction link presence, soft-deletion state, transaction kind, amount, account, currency and settlement reference.
- For reversed settlements, checks that exactly one valid opposite transaction exists with the expected reversal reference.
- Compares each ledger entry's stored `settled_minor` with the sum of active (non-reversed) settlement rows and checks that the stored total is within the entry amount.
- Adds a Ledger screen audit action that lists findings. It never repairs or edits financial records.
- Findings include stable issue codes and related party, entry, settlement, currency and amount context where available.

## Flutter/Dart setup delivered
- `.flutter-version` pins Flutter 3.38.5 (Dart ships with the Flutter SDK).
- `scripts/setup_flutter.sh` installs that exact Flutter tag under `~/.local/share/flutter/3.38.5` and prints the PATH command.
- `scripts/verify_flutter.sh` runs version checks, `flutter doctor -v`, dependency resolution, formatting, analyzer, Flutter tests and an Android debug build when Android SDK environment variables are configured.
- `.github/workflows/flutter-ci.yml` automates formatting, analysis, tests and Android debug APK build on GitHub Actions.

## Environment verification in this delivery session
- Flutter and Dart were not installed in the execution environment.
- An attempt to reach the official Flutter Git distribution failed because DNS/network access is unavailable (`Could not resolve host: storage.googleapis.com`). Therefore this session did not install the SDK and did not run Dart format, Flutter analyzer, Flutter tests or Android builds.
- The pinned setup and CI files are delivered, but the SDK is **not yet available in this current execution environment**. Run the setup script in an internet-connected development machine or use the CI workflow to provision it.
- No financial data repair is performed by the audit.
