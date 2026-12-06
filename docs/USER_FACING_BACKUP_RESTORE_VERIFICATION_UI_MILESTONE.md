# User-Facing Backup Restore Verification UI Milestone

## Delivered

- Added `ProfileBackupRestoreScreen` at `/profiles/backup/restore`.
- Added a Profiles screen action to select and verify an encrypted `.mmbak` file for the currently open profile.
- Uses the selected file's bytes, prompts for the backup password, and authenticates the password-protected AES-GCM container against the active profile ID.
- Decodes the bounded backup archive, validates the profile manifest and required key/recovery envelope entries, and stages the authenticated payload in the app temporary directory using `BackupRestoreStager`.
- Displays the archive entry names and sizes after the checks pass.
- Deletes the temporary staging directory in a `finally` block.
- Does not modify the live database, receipts, key envelopes, or registry.

## Deliberate scope boundary

This is a backup-file authentication and structure-inspection screen, not a completed restore operation. It does not yet unwrap the staged database key and receipt key, run `BackupRestoreIntegrityVerifier`, import recovery material, or invoke `BackupRestoreCommitCoordinator`. The UI explicitly tells the user that a successful check does not establish database or receipt integrity and that no live data has been restored.

The current backup format is bound to the profile ID embedded in the encrypted container. This screen therefore requires the matching profile to be open. Cross-profile restore and restore into a newly created profile are not supported by this milestone.

## Verification limits

Flutter and Dart SDKs are not available in the execution environment. No `flutter analyze`, Dart formatter, Flutter unit/widget test, Android build, or iOS build was run. Source-level checks and ZIP integrity checks are reported separately in the delivery notes.
