# Milestone 76: Journal Lock Symlink Rejection

## Change

Added a regression test for a symbolic link placed at the transaction
journal's lock-file path.

The test creates a separate target file with sentinel content, creates the
expected `.lock` path as a symlink to that target, and invokes
`readSnapshots()`. It verifies that:

- the operation fails with `FileSystemException`;
- the symlink still points to the same target;
- the target's contents remain unchanged; and
- no transaction journal file is created.

This exercises the lock-path type check in the journal store, not only the
journal-data-file symlink check.

## Production behavior

No production code changed in this milestone. The test covers the existing
fail-closed lock-path validation.

## Validation

- Static source assertions: passed.
- ZIP integrity: checked after packaging.
- Native C++ host suite: run; it does not exercise this Dart test.
- Flutter/Dart tests and analyzer: not run if the SDK is unavailable.
- Android/iOS builds: not run.

## Limitations

The Dart journal store still uses portable path-based checks and file locking.
This test does not establish race-free symlink protection or native durable
flush guarantees for the Dart implementation.
