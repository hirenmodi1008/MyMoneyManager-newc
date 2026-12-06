# Database Recovery & Financial Data Consistency Audit

## Changes

The SQLCipher profile database integrity verification now checks two independent SQLite diagnostics:

1. `PRAGMA integrity_check` must return `ok`.
2. `PRAGMA foreign_key_check` must return no rows.

The checks run during profile database open through the existing `verifyIntegrity()` call. A structural error or a foreign-key violation prevents the handle from being accepted as healthy. Existing profile metadata ownership verification remains in place after these checks.

A small pure validation function was extracted so its acceptance/rejection contract can be unit-tested without requiring a native SQLCipher database.

## Tests added

`test/core/database/sqlcipher_integrity_verification_contract_test.dart` covers:
- clean structural and relational checks;
- empty integrity-check output;
- structural corruption diagnostic;
- foreign-key violation despite a clean structural integrity result.

## Scope and limitations

This milestone does not automatically repair a damaged database. It fails closed and reports a `StateError`; recovery must use the app's existing backup/restore workflow.

These tests validate interpretation of SQLite diagnostic results. They do not run the native SQLCipher engine, inject physical database corruption, or verify recovery after Android/iOS process termination. Real-device SQLCipher integration testing remains necessary.

Flutter/Dart SDK was unavailable in the environment, so automated tests, analyzer, formatter, and platform builds were not executed.
