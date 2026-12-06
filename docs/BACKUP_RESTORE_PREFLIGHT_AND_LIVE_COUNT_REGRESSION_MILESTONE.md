# Backup Restore Preflight and Live Count Regression Milestone

## Added Dart regression coverage

Expanded `backup_restore_commit_live_authentication_test.dart` with:

- A successful cryptographic report whose table counts differ from the verified
  staging report must reject the installed generation and restore the previous
  database and receipt directory.
- A verification report naming a different profile must be rejected before
  the live database, receipts, or restore journal are changed.
- A database key with an invalid length must be rejected before live files are
  preserved or replaced.

The tests exercise the existing restore coordinator contract. No production
implementation was changed in this milestone.

## Validation boundary

Python tooling tests check that these Dart regression cases and the relevant
preflight/count-comparison guards exist in source. They do not execute Dart
code or simulate SQLCipher encryption, filesystem crash consistency, or
Android/iOS storage behavior. Run the targeted Flutter test and full Flutter
suite with the supported Flutter SDK before release.
