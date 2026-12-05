# Milestone 204: Ledger settlement lifecycle integration audit

## Scope

Add a single cross-audit SQLite fixture that exercises the complete settlement lifecycle instead of testing only isolated audit queries. The fixture uses the exact SQL extracted from `FinancialIntegrityAuditRepository`.

## Work completed

- Simulated creation of a partial receivable settlement and its original income transaction.
- Simulated editing the settlement amount, original transaction amount and stored ledger aggregate together.
- Simulated reversal with the required reversal expense, reference, timestamp and reopened outstanding amount.
- Checked party settlement aggregate, party overpayment, account balance impact, active/reversed original transaction integrity, reversal integrity, lifecycle timestamps, orphan references and duplicate transaction references together.
- Deliberately corrupted the reversal amount and verified both the reversal-shape audit and account-balance-impact audit reported the defect.
- Deliberately corrupted the stored ledger aggregate and verified the party aggregate audit reported it.
- No production finance data or repository behavior was modified. The test fixture is isolated in an in-memory SQLite database.

## Verification

- Baseline full Python tooling suite before this change: 1,024 passed.
- Focused Financial Integrity suite after adding the integration fixture: 33 passed.
- Full Python tooling suite after change and test-fixture cleanup: 1,029 passed, 0 failed.
- Re-run with `PYTHONTRACEMALLOC=5` and `-W always::ResourceWarning`: 0 ResourceWarnings after registering cleanup for in-test SQLite fixtures.
- Dart/Flutter tests and platform builds: pending SDK/toolchain availability; neither `flutter` nor `dart` is available on PATH.

## Validation boundary

This is a SQLite/source integration test of the actual audit SQL. It does not execute the Dart repository's settlement mutations in a Flutter runtime and is not Android/iOS device validation.

## Additional issue found and fixed

The full suite initially passed but emitted `ResourceWarning` messages because SQLite connections created by test fixtures were not consistently closed. The affected test methods now register `self.addCleanup(db.close)`. The complete suite was rerun with ResourceWarnings enabled and tracemalloc active; no ResourceWarnings remained. This changes test hygiene only, not application financial behavior.
