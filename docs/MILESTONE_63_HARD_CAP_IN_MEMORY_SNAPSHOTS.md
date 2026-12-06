# Milestone 63: Hard Cap for In-Memory Verified Snapshots

## Change

Added `VerifiedFileStagingAdapter.maximumInMemorySnapshotBytes`, fixed at
16 MiB. `readVerifiedBytes()` now rejects a caller-provided maximum above this
ceiling before opening the staged artifact.

The existing explicit caller bound remains required. A snapshot is therefore
accepted only when:

- the caller's bound is non-negative and no greater than 16 MiB;
- the receipt length is non-negative and no greater than the caller's bound;
- the receipt digest has the expected SHA-256 representation;
- the file's streamed length and digest match the receipt.

Artifacts larger than 16 MiB must use the verified-handle path or a future
streaming consumer, rather than accumulating the whole artifact in memory.

## Safety boundary

The hard cap prevents a caller from accidentally defeating the bounded-read
design by passing an arbitrarily large limit. It does not make Dart filesystem
opens race-free, and it does not implement portable `O_NOFOLLOW`, fsync,
atomic promotion, or a receipts-directory transaction.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Flutter/Dart tests and analyzer: not run unless SDK is available.
- Android/iOS builds: not run.
- Native C++ host tests do not exercise this Dart implementation.
