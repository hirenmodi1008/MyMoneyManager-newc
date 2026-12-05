# Restore Rollback Receipt Parent Directory Safety Milestone

## Production hardening

The rollback cryptographic authenticator previously checked the receipt's
final path component without following symbolic links. This did not establish
that intermediate directories in the relative receipt path were real
directories.

It now walks every relative path component from the already-validated receipt
root. Every intermediate component must be a real directory and the final
component must be a regular file. Each type check uses
`FileSystemEntity.type(..., followLinks: false)`.

The existing relative-path traversal checks remain in place. The new checks
are read-only and fail closed when a parent directory is missing, a symlink,
or another filesystem entry type.

## Regression coverage

Added a Dart source-contract test and a Python tooling check for intermediate
directory validation.

## Validation limits

This is a best-effort sequence of path checks, not an atomic open-with-no-follow
operation. Filesystem entries could change between validation and read, and
symlinked ancestors above the supplied receipt root are not eliminated by
these checks. Flutter/Dart execution and Android/iOS filesystem testing remain
necessary.
