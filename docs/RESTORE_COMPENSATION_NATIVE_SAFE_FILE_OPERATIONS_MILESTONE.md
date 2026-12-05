# Restore Compensation Native Safe File Operations

## Scope

Adds a narrow native operation for promoting one generated staged regular file
to a new name inside an app-private restore staging directory. The Dart API
accepts generated filenames only, never arbitrary paths. Existing destinations
are never overwritten.

## Android behavior

Android uses `link(source, destination)` to atomically create a second hard
link only when the destination does not exist. It syncs the staged file,
syncs the containing directory, unlinks the old staged name, and syncs the
directory again. This is deliberately **not** described as an atomic rename.
If interrupted after link creation, both names can remain and require recovery.
It is limited to regular files on the same filesystem.

## iOS behavior

iOS uses `renamex_np(..., RENAME_EXCL)` for an exclusive same-directory rename.
It syncs the staged file before the rename and syncs the containing directory
afterward. If the final directory sync fails, the rename may already have
occurred; callers must inspect the staging directory and must not blindly retry.

## Safety boundaries

- Native code creates/uses only its app-private `restore_staging` directory.
- Source and destination names are validated generated names with fixed suffixes.
- Source must be a regular non-symlink file.
- Existing destination paths are rejected; the native exclusive primitive is
  still the final race-safe no-replace guard.
- No operation targets the live SQLCipher database or receipt directory.
- Android does not claim atomic rename; its capability flag remains false.
- Native exclusive process locks remain unsupported.
- Any ambiguous result requires inspection/recovery, not automatic retry.

## Validation status

Python source-contract tests verify the intended code paths and confinement.
Flutter/Dart tests, Kotlin/Swift compilation, Android/iOS builds, device tests,
filesystem-specific behavior, concurrent-call tests, and crash/power-loss
testing require SDK-equipped platform runners and remain unverified here.
