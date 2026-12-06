# Milestone 62: Bounded Verified Byte Snapshot

## Change

Added `VerifiedFileStagingAdapter.readVerifiedBytes()` for consumers that need
an immutable in-memory snapshot rather than a live filesystem handle.

- Requires an explicit `maximumBytes` bound.
- Rejects negative bounds, invalid receipt digests, and receipts larger than
  the caller's bound before opening the file.
- Checks that the staged path is a regular file without following links.
- Reads from one open handle in 64 KiB chunks while calculating SHA-256.
- Rejects over-length, under-length, and digest-mismatched content.
- Returns an unmodifiable byte list only after complete verification.
- Closes the file handle on success and failure.

This makes the returned bytes independent of subsequent file replacement or
modification. It is intended for bounded artifacts only. Large files should
continue to use `openVerified()`, whose returned handle can still observe
subsequent writes to the same inode.

## Safety boundary

Dart still does not expose portable `O_NOFOLLOW` or descriptor-relative open
semantics. The path-check/open race remains. This does not implement atomic
promotion, portable file+parent fsync, or a receipts-directory transaction.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Flutter/Dart tests and analyzer: not run unless a Dart/Flutter SDK is available.
- Android/iOS builds: not run.
- Native C++ host tests: do not exercise this Dart change.
