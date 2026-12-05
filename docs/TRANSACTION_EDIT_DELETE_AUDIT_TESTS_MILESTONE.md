# Transaction Edit, Delete, Restore and Audit Tests

Added fake-profile-database unit tests covering repository behavior for editing, soft deletion, restore, idempotent deletion, and audit-event creation.

The tests assert that edits update only the supported detail fields and append a `details_updated` audit event; non-positive edit amounts and missing/deleted records are rejected. Soft delete marks an active row and emits `soft_deleted`, repeated soft deletion is a no-op, and restore clears the deletion flag and emits `restored`. Restoring active or missing rows is rejected.

These are unit tests against a fake `ProfileDatabaseHandle`. They do not exercise SQLite/SQLCipher transactions or prove on-disk rollback behavior. Flutter/Dart SDK execution is required to validate compilation and runtime behavior.
