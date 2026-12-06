# Backup Restore Database Install Failure Recovery Milestone

## Regression coverage and test-suite repair

- Added a controlled failure to the backup restore fake database factory. It
  throws during the database installation call, after the coordinator has
  moved the old receipt directory and installed the staged receipt generation.
- Added a Dart regression test asserting the old database remains unchanged,
  old receipts are restored, staged receipts are absent, and the durable
  restore journal plus previous database copy are retained for recovery.
- Repaired the placement of the previously added table-count, wrong-profile,
  and invalid-key tests so all of them are inside `main()` and are registered
  by Flutter's test runner. Previously, a closing brace had ended `main()`
  before those tests, which would have prevented their execution.

No production restore coordinator logic was changed.

## Validation limits

The Python tooling tests verify the Dart test registration and failure
assertions at source level. They do not execute Dart tests. Flutter SDK and
SQLCipher runtime failure injection are still needed to validate the actual
restore path on Android and iOS.
