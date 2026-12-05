# Milestone 98: Expected Inventory NUL-Path Rejection

## Change

The rollback receipt inventory's canonical relative-path validator now rejects
the NUL character (`U+0000`). A NUL cannot be represented as part of a valid
filesystem path on supported Android/iOS filesystems, but a caller-created
expected inventory could previously include it and pass the lexical path
checks.

Rejecting it during expected-inventory validation keeps malformed metadata
from being treated as a canonical inventory and avoids starting filesystem
traversal for that invalid expectation.

## Coverage

Added a Dart test that supplies an expected receipt path containing an embedded
NUL and verifies that `matches()` returns `false`.

## Scope and limitations

This is a lexical metadata validation improvement. It does not claim to remove
path-based filesystem TOCTOU races or replace native descriptor-relative
filesystem operations. Flutter/Dart tests and platform builds must still be
run in an environment with the relevant SDKs.
