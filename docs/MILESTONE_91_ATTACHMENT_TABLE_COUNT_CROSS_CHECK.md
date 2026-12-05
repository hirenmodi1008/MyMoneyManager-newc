# Milestone 91: Attachment Table Count Cross-Check

## Production change
The rollback cryptographic authenticator already counts the `transaction_attachments` table and separately loads its attachment rows for receipt verification. It now cross-checks the table count against the number of rows returned before authenticating individual receipts. A mismatch fails authentication rather than allowing potentially inconsistent attachment metadata to proceed.

This complements the generation decision planner's checks that an authenticated report has complete, nonnegative attachment counts and that every attachment receipt was authenticated.

## Tests added
- The compensation-generation orchestration test supplies an inconsistent fake rollback report and verifies that it is classified as authentication failure, with no successful counts exposed.

## Safety limits
The authenticator remains read-only. This additional comparison is not a database snapshot guarantee and does not replace transaction-level consistency or filesystem race protections. Flutter/Dart tests and builds require the Flutter SDK and were not run in this environment. Python source-contract tests and native C++ host tests do not replace Dart tests, Android/iOS builds, or device testing.
