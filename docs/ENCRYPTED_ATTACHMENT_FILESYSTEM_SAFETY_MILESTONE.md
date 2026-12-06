# Encrypted Attachment Filesystem Safety Milestone

## Changes
- Receipt reads accept only the canonical profile- and transaction-scoped relative path.
- Receipt storage root and each parent directory are checked with `followLinks: false`.
- Reads require a regular-file leaf and cap encrypted payload reads at 15 MiB plus the 12-byte nonce and 16-byte authentication tag.
- The bounded read checks advertised length against bytes read and clears a mismatched temporary buffer.
- Receipt removal validates the stored path before deleting the database row and refuses symlink/special-file targets.

## Validation
- Python tooling source-contract tests are included.
- Dart source-contract tests are included but have not been executed because the Flutter/Dart SDK is unavailable.
- These checks reduce path traversal, symlink-parent, special-file, and unbounded-read exposure. They do not provide an atomic no-follow file descriptor open, so a filesystem race between validation and later use remains a platform-level limitation.
