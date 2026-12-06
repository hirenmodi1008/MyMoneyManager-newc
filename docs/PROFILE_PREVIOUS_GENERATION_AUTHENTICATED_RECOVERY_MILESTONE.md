# Profile Previous-Generation Authenticated Recovery

## Scope

Connects the recovery review screen to the existing rollback authenticator and
rollback executor for an eligible previous-generation journal.

## Execution sequence

1. Require the decision planner to mark previous-generation recovery ready.
2. Ask the user for the master password and verify it.
3. Re-inspect the journal and require it to match the reviewed journal.
4. Unwrap the profile database key and read the profile receipt key.
5. Authenticate the preserved previous-generation database read-only:
   SQLCipher integrity, foreign-key check, profile ownership, table counts,
   attachment references, and AES-GCM authentication of every referenced
   receipt.
6. Show the authenticated receipt count and request a separate explicit
   confirmation.
7. Close all database sessions and verify no handles remain.
8. Re-inspect journal/artifact state and require it to remain unchanged.
9. Invoke `RestoreRollbackExecutor`, which preserves the current generation,
   installs the previous database and receipt directory, authenticates the
   installed generation again, and writes a recovery marker.
10. Reopen the profile and clear transient key copies.

## Safety boundaries

- Invalid journals and missing rollback artifacts remain blocked.
- This action only restores a previous generation when a previous database
  existed and both rollback artifacts are present.
- It does not remove the original restore journal or recovery marker. A
  separate marker reconciliation/cleanup decision remains necessary.
- The executor's best-effort rollback is not a filesystem-wide atomic
  transaction. If a failure occurs, preserve every recovery artifact and
  inspect the journal/marker before retrying.
- If execution succeeds but profile reopen fails, the screen reports an error;
  do not repeat recovery blindly.
- Flutter/Dart tests and Android/iOS builds have not been run in this environment.
