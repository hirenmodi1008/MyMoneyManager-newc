# Milestone 59: Flutter staged receipt revalidation

## Implemented

- Added `VerifiedFileStagingAdapter.verify(VerifiedStagedFile)` to revalidate a staged artifact before a later caller uses it.
- The verification checks that the current path is a regular file without following a final symlink, opens it once, and streams bytes through SHA-256 while counting the exact length.
- Post-copy verification now uses the same single-open inspection helper rather than separate path-based `length()` and `openRead()` passes.
- Added tests for detecting post-staging content modification and rejecting a staged path replaced with a symlink.
- Updated the Flutter-first migration inventory description. No new Kotlin, Java, or Python application code was added.

## Safety boundary

This is detection and revalidation, not a race-free filesystem guarantee. Dart still does not expose portable `O_NOFOLLOW` or descriptor-relative open operations. The path type check and subsequent open can race, and the receipt does not lock the file against changes after verification. It does not implement atomic promotion, fsync of the parent directory, or a receipts-directory transaction. `mayExecuteReceiptsDirectoryTransaction` remains `false`.

## Verification status

Source-level checks and archive integrity checks were run for this milestone. Flutter tests/analyzer and Android/iOS builds are not claimed as passing unless executed in an environment with the required SDKs.
