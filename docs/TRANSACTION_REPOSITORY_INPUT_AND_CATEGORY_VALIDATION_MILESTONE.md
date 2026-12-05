# Transaction Repository Input and Category Validation Tests

## Scope

Expanded `transaction_repository_validation_test.dart` using a recording fake `ProfileDatabaseHandle`.

## Added test coverage

- Zero and negative amounts are rejected before opening a database transaction.
- Unsupported transaction kinds are rejected before database access.
- Transfers cannot carry a category.
- Income and expense transactions cannot specify a destination account.
- A category must be active and its kind must match the transaction kind.

## Existing coverage retained

The test file continues to cover valid transfer persistence, missing/archived accounts, currency mismatch, same-account transfers, and profile ownership enforcement.

## Limitations

These are repository-level unit tests using a fake database handle. They do not exercise SQLite/SQLCipher constraints or platform storage. Flutter and Dart SDKs were unavailable in the build environment, so tests, formatting, analysis, and app builds were not executed.
