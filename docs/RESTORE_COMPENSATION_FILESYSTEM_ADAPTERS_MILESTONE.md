# Restore Compensation Filesystem Journal Store and Verified Staging

This milestone adds a concrete append-only transaction journal store and a
verified regular-file staging adapter.

## Filesystem journal store

- Requires an existing real journal directory and a constrained generated
  transaction filename.
- Uses a persistent sibling lock file and an exclusive OS file lock for each
  read/write operation.
- Creates the journal with exclusive-create semantics. It refuses to overwrite
  an existing journal.
- Appends each immutable JSON snapshot as a newline-delimited record and calls
  `flush()` before returning.
- Reads are bounded to 1 MiB and 256 records. Symlinks/special entries,
  malformed JSON, identity changes, and partial final records are rejected.
- A partial record is retained for manual recovery. The store never truncates,
  deletes, or rewrites an existing journal.

## Verified file staging

- Accepts only a regular source file and a real destination directory.
- Checks the source length and SHA-256 against the authenticated expected values.
- Creates the staging file exclusively, streams the copy, flushes it, and
  rechecks the staged file's length and SHA-256.
- Refuses to overwrite an existing staging path.
- Does not promote the staged file to a canonical database path and does not
  replace or delete any existing data.

## Platform and durability limits

Dart's portable `RandomAccessFile.flush()` does not provide a documented
cross-platform fsync plus parent-directory-fsync guarantee. Likewise, Dart's
portable `File.rename()` does not expose an atomic no-replace primitive with
uniform Android/iOS guarantees. Therefore this milestone deliberately does not
claim power-loss durability or implement canonical file replacement. A native
platform adapter and crash-injection verification are still required before
destructive restore execution can be enabled.

## Validation

Python source-contract tests are included. Dart runtime tests are included but
require Flutter/Dart SDK execution. Android/iOS builds, platform-specific lock
semantics, and power-loss/device crash tests remain pending.
