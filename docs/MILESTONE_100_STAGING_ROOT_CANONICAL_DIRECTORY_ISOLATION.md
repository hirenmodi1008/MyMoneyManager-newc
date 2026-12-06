# Milestone 100: Staging Root Canonical Directory Isolation

## Change

The selected-generation final integrity verifier now rejects a native staging
root that is equal to or located inside either canonical profile storage
directory:

- the canonical database directory;
- the canonical profile receipt directory.

Previously, it verified that the staged database and receipt archive were
direct children of the supplied staging root and were not textually equal to
the canonical database file or receipt directory. That did not prevent the
staging root itself from being the canonical receipt directory, allowing
staged artifacts to be placed inside the live receipt tree while still
satisfying the direct-child checks.

The verifier now uses normalized path equality and `path.isWithin` to reject
that overlap before marking staged artifacts isolated.

## Coverage

Added Dart and Python source-contract assertions for both canonical storage
directories and the ancestor/descendant check.

## Scope and limitations

This is a lexical normalized-path boundary check. It does not prove physical
filesystem identity or eliminate symlink/path-based TOCTOU races. The verifier
remains read-only and does not authorize installation.
