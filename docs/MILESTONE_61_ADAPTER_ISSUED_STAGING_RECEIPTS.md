# Milestone 61: Adapter-Issued Staging Receipts

## Change

`VerifiedStagedFile` now has a library-private constructor. A caller can no
longer create a receipt by supplying an arbitrary filesystem path, length, and
SHA-256 value. Only `VerifiedFileStagingAdapter.stage()` issues a receipt after
the streamed copy and post-copy destination verification succeed.

The receipt path is normalized and absolute. `openVerified()` continues to
revalidate the file type, exact length, and SHA-256 before returning the open
handle positioned at byte zero.

## Safety boundary

This narrows the API surface. It does not make a receipt a permanent guarantee:
the file can change after staging, so it is revalidated before consumption.
Dart still does not provide portable `O_NOFOLLOW` or descriptor-relative open
semantics, so the path-check/open race remains. It does not implement atomic
promotion, fsync of the parent directory, or a receipts-directory transaction.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Flutter/Dart tests and analyzer: not run unless a Dart/Flutter SDK is available.
- Android/iOS builds: not run.
- Native C++ host tests: rerun separately; they do not test this Dart change.
