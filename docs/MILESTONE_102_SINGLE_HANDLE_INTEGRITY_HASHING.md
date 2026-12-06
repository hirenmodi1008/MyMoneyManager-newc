# Milestone 102: Single-Handle Integrity Hashing

## Change

The selected-generation final integrity verifier now opens each integrity
input once and reads both its length metadata and its content through the same
`RandomAccessFile` handle.

Previously, it checked the path's type and length, then used `File.openRead()`
and queried the path length again. A path replacement between those separate
operations could cause the recorded length and hashed bytes to refer to
different file objects.

The updated method:
- opens a single read handle;
- obtains the initial length from that handle;
- hashes chunks read from that same handle;
- checks the byte count and final length on that handle; and
- closes the handle in a `finally` block.

## Coverage

Added Dart and Python source-contract tests requiring the single-handle
operations and prohibiting the previous separate `File.openRead()` and
`File.length()` calls inside `_fileFacts`.

## Scope and limitations

This reduces path re-resolution between length and content reads. It does not
prevent mutation of the same underlying file while the handle is open, detect
every same-length rewrite, or make the earlier path type check race-free.
Native descriptor-relative no-follow operations are still needed for stronger
filesystem identity guarantees.
