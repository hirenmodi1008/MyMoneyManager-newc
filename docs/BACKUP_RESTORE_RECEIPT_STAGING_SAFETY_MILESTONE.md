# Backup Restore Receipt Staging Safety Milestone

## Added Dart regression tests

Expanded backup restore commit tests to cover two receipt staging failures:

- If the verified report expects attachments but the staged profile receipt
  directory is missing, commit must reject during preflight. The old database
  and old receipt directory must remain untouched, and no commit journal should
  be created.
- If staged receipts contain a symbolic link, the coordinator must reject the
  staged receipt tree. The test checks that the old receipt directory is
  restored, the live database remains unchanged, the external link target is
  not modified, and recovery artifacts remain available.

The existing production coordinator already checks for a missing receipt
directory when attachments are expected and rejects symbolic links during
receipt copying. No production code was changed.

## Validation limits

Python tooling tests verify the new Dart regression cases and existing source
guards. They do not execute Dart tests or confirm symbolic-link behavior on
every supported mobile filesystem. Run the Flutter test suite on the supported
SDK and device platforms before release.
