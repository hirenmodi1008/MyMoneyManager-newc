# Profile Backup Restore Screen Commit Integration

## Scope

Connects the existing backup verification screen to the staged-data restore
readiness coordinator and the existing session-shutdown / rollback-protected
database-and-receipt commit path.

## User flow

1. Select a `.mmbak` file.
2. Enter the backup password and master password.
3. Authenticate the archive, manifest, required entries, registry snapshot,
   portable key envelopes, staged SQLCipher database, and encrypted receipts.
4. Keep the verified stage in the app's temporary directory while the screen
   remains open.
5. Press **Restore verified backup**.
6. Confirm the destructive replacement in a separate dialog.
7. Re-enter and verify the master password.
8. Recheck the installed local database key and receipt key against the staged
   backup by running the staged cryptographic verifier with those local keys.
9. Close active database sessions, commit database and receipt files using the
   existing rollback journal, then reopen the restored profile.

## Important safety boundaries

- The commit path uses the already-installed local database and receipt keys.
  It does not silently replace local secure-storage keys.
- If the backup's encrypted database or receipts do not authenticate with the
  installed local keys, commit is rejected.
- The profile registry snapshot and registry recovery envelope are verified
  during inspection but are not installed by this screen.
- This is a same-profile restore for a profile already present on the device.
  It is not a full new-device bootstrap workflow.
- The database and receipt directory are not one filesystem-atomic object.
  Existing rollback journal and recovery behavior remain responsible for
  interrupted commit handling.
- If commit succeeds but reopening the profile fails, the screen reports that
  distinction and instructs the user to reopen from Profiles.
- Staged data is deleted when the screen is disposed or after successful
  restore. A process crash can leave a staging directory requiring cleanup.

## Validation status

Static source checks and ZIP integrity are performed for this milestone.
Flutter/Dart tests and Android/iOS builds require the SDK and are not run in
this environment.
