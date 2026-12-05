# Restore Compensation Transaction Protocol and Write-Ahead Journal

This milestone introduces the transaction protocol for a future compensation
recovery executor. It is deliberately a protocol and write-ahead orchestration
layer, not a filesystem mutator.

## Transaction ordering

1. Preserve the currently live encrypted database.
2. Preserve the currently live receipt directory.
3. Install the explicitly selected generation's receipt directory.
4. Install the explicitly selected generation's database.
5. Cryptographically verify the complete installed generation.

The journal rejects out-of-order steps. Rollback is only eligible after both
live resources have been preserved. Rollback ordering is receipt restoration,
database restoration, then cryptographic verification of the restored live
generation.

## Write-ahead behaviour

Before an injected operation callback runs, the step runner persists an
`in_flight_operation` journal snapshot. After the operation succeeds, it persists
the completed phase. If the operation or the completion write fails, the
in-flight intent remains the recovery evidence. The protocol does not guess
whether an interrupted filesystem operation completed and does not automatically
resume it. Such a state requires manual recovery while the profile remains locked.

The journal has a bounded JSON codec, profile ID, original compensation marker
path, SHA-256 marker digest, explicit generation choice, completed operations,
in-flight operation, phase, and bounded machine-safe error code. Decode validates
the journal shape and operation ordering.

## Important implementation boundary

No concrete filesystem journal store or file-replacement adapter is enabled in
this milestone. An adapter must demonstrate durable flush, exclusive journal
creation, safe same-volume replacement, no-follow path validation, and supported
Android/iOS filesystem semantics before it can be connected. No database or
receipt file is moved, replaced, deleted, or unlocked by this milestone.

## Validation

Python source-contract tests are included. Dart runtime tests are included but
require Flutter/Dart SDK execution. Flutter analysis, Android/iOS builds, and
device-level crash-injection tests remain pending.
