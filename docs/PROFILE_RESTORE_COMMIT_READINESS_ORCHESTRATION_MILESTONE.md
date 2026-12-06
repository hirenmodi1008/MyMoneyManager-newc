# Profile Restore Commit Readiness Orchestration

## Scope

Adds a final orchestration boundary that connects the installed profile and
key material to the existing staged-backup verifier and session-safe restore
execution coordinator.

## Sequence

1. Confirm the target profile exists exactly once in the local registry.
2. Confirm the profile's local database-key envelope exists.
3. Unwrap the database key with the verified master password.
4. Read the installed 256-bit receipt key from secure storage.
5. Run read-only SQLCipher integrity, foreign-key, profile-ID, table-count,
   and encrypted receipt authentication checks against the staged backup.
6. Confirm the verification report belongs to the target profile and every
   attachment was authenticated.
7. Invoke the existing execution coordinator, which closes active sessions
   and then invokes the rollback-protected database/receipt commit coordinator.
8. Clear transient key copies in `finally`.

## Tests added

- Valid staged verification proceeds to commit.
- Missing or duplicate registry profile is rejected before verification.
- Missing database key is rejected before verification.
- Incomplete attachment verification is rejected before commit.
- Wrong-profile verification report is rejected before commit.

## Important boundaries

This coordinator expects the profile registry snapshot and portable database
and receipt key envelopes to have already been installed on the new device.
It does not install those envelopes, does not integrate a user-facing restore
screen, and does not provide one atomic transaction spanning secure storage,
the registry file, database file, and receipt directory. The database and
receipt commit retains its existing rollback journal and live authentication.

Flutter/Dart tests and Android/iOS builds have not been run in this environment
because the Flutter and Dart SDKs are unavailable.
