# Restore Compensation Crash-Recovery Reconciliation

## Scope

Adds a read-only reconciliation layer combining:
- transaction journal snapshots,
- native staged-promotion inspection state, and
- independently authenticated live/preserved-current generation reports.

All three inputs must refer to the same expected profile and compensation
marker fingerprint.

## Reconciliation rules

- Empty journal history is blocked.
- Any snapshot with a different profile, marker path, or marker digest forces
  manual review.
- Completed operation history must remain a prefix as snapshots advance.
- An in-flight operation is uncertain after interruption. It is not treated as
  completed unless a later snapshot records that exact operation as completed.
- A journal already marked `manualRecoveryRequired` stays in manual review.
- Ambiguous, unsafe, or unavailable native staging state forces manual review.
- Both generation reports must be present and bound to the same profile and
  marker digest. Only reports whose status is authenticated are listed as
  eligible evidence.

## Output and safety

The report can identify authenticated candidate evidence, but it does not
select a generation or authorize execution. `canExecuteRecovery`,
`canUnlockProfile`, and `canDeleteArtifacts` are always false. Every report
requires manual review. No file writes, renames, deletes, retries, or profile
unlock operations are performed.

The reconciler does not replace the fresh re-authentication gate. A later
execution stage must still obtain an explicit user choice, re-authenticate
immediately before mutation, preserve rollback data, and validate every staged
file by expected length and cryptographic digest.

## Validation status

The Python source-contract suite passed. Flutter/Dart tests, Kotlin/Swift
compilation, Android/iOS builds, and real-device interruption tests remain
unverified because platform SDKs are unavailable in this environment.
