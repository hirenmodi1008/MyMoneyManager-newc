# Restore Compensation Explicit Execution Approval

## Scope

Adds a profile-bound explicit approval gate after fresh generation
reauthentication. Approval requires all of the following:

1. A `FreshRecoveryAuthorization` in `authorizedForReviewOnly` state.
2. A selected generation whose latest authentication report is successful.
3. The exact phrase `APPROVE RESTORE <profile-id>`.
4. An explicit acknowledgement of the irreversible-risk statement.
5. A platform-backed rollback-readiness verifier that confirms a complete,
   authenticated rollback database and receipt manifest, valid SHA-256
   fingerprints, non-zero database length, durable transaction journal
   persistence, and isolated staging.

## Rollback evidence contract

The approval gate accepts a verifier callback. A production implementation
must independently inspect and authenticate the actual preserved database and
receipt tree, verify their expected profile/generation and hashes, verify the
journal persistence guarantee on the target filesystem, and confirm staging
is isolated. Caller-provided booleans or test doubles are not production
evidence.

Evidence must be bound to the same profile, marker path, and marker digest as
the fresh authentication result. Exceptions, missing flags, malformed hashes,
zero-length database evidence, and identity mismatches fail closed.

## Approval scope

A successful approval receipt permits only starting the separate transaction
protocol. It is not a raw filesystem capability. It does not permit direct
canonical file mutation, profile unlock, or recovery artifact deletion.
Existing transaction write-ahead journaling and rollback steps remain
mandatory. No filesystem mutation is performed by this milestone.

## Explicit non-goals

- No actual UI confirmation screen is wired yet.
- No production rollback-readiness verifier is wired yet.
- No canonical database or receipt replacement is enabled.
- No profile unlock or cleanup is enabled.
- No automatic retry or recovery is introduced.

## Validation status

Python source-contract tests passed. Flutter/Dart tests, Kotlin/Swift
compilation, Android/iOS builds, integration tests, and real device crash
validation remain unverified because the SDK-equipped runners are unavailable.
