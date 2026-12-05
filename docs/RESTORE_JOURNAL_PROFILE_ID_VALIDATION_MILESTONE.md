# Restore Journal Profile ID Validation Milestone

## Production hardening

The crash-recovery journal parser now validates the embedded profile ID before
constructing any profile-scoped rollback or receipt paths.

Accepted identifiers are 1 to 128 characters and may contain only ASCII
letters, digits, underscores, and hyphens. This matches the identifier format
used by the recovery marker validation layer. IDs containing punctuation,
path separators, whitespace, or other unexpected characters are treated as
untrusted journal data and produce an invalid recovery item.

## Regression coverage

Added Dart tests for a profile ID containing punctuation, an empty ID, and an
ID longer than 128 characters. Invalid identifiers must not be exposed as a
trusted profile ID or produce trusted rollback paths.

## Validation limits

Python tooling tests verify the source guard and Dart test cases. They do not
execute the Dart filesystem tests. Flutter SDK and platform validation remain
necessary before release.
