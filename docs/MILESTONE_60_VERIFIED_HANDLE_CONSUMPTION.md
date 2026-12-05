# Milestone 60: Verified Handle Consumption

## Change

`VerifiedFileStagingAdapter.openVerified` now validates a `VerifiedStagedFile` receipt and returns the same open `RandomAccessFile` handle used to compute the validation hash. The handle is rewound to offset zero before it is returned. Callers own the handle and must close it.

`verify` now delegates to `openVerified` and closes the returned handle. The filesystem migration inventory describes the new same-handle consumption behavior.

## Why

A caller that separately verifies a path and then reopens that path for consumption creates an avoidable gap: the path can be replaced between those operations. Reading from the returned handle avoids that second path lookup and continues to reference the already-open file object.

## Limits

Dart does not expose a portable `O_NOFOLLOW` or descriptor-relative open contract here. The path type check and open therefore retain a theoretical race. The handle is not an OS lock, and another process may still modify the underlying file contents while it is open. This is not atomic promotion, durable sync, or authorization to execute a receipts-directory transaction.

## Validation

Added a test that reads the staged bytes from the exact handle returned by `openVerified`, then checks that ordinary post-staging modification is rejected. Flutter tests and analyzer require a Flutter/Dart SDK and must be run in a configured Flutter environment.
