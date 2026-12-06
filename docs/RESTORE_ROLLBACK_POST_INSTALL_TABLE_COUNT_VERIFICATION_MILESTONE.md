# Restore Rollback Post-Install Table Count Verification Milestone

## Production hardening

After installing the preserved previous generation, the rollback executor
already re-authenticated the installed SQLCipher database and receipt files.
It now also compares the complete table-count map from the post-install
authentication report with the earlier authenticated rollback report.

The comparison checks both map length and every expected table key/value pair.
A missing, additional, or changed table count causes the rollback operation to
fail verification and enter its existing best-effort rollback path.

This supplements cryptographic database integrity, foreign-key validation,
profile identity, and receipt authentication. Row counts are an additional
consistency check, not a replacement for those validations.

## Regression coverage

Added a Dart source-contract test and Python tooling test that check all
table-count keys and values are compared.

## Validation limits

The Dart test was not executed because Flutter/Dart SDK tooling is unavailable
in this environment. Python tests validate source contracts only. Runtime
rollback and injected post-install mismatch testing remain necessary.
