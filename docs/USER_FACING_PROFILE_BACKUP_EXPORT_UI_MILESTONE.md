# User-Facing Profile Backup Export UI Milestone

## Delivered

- Added `ProfileBackupExportScreen` at `/profiles/backup/export`.
- Added an Export active profile backup action to the Profiles screen.
- The screen requires an open profile and asks the user to verify the master password.
- The user chooses a separate backup password, enters it again for confirmation, and must use at least 12 characters.
- The screen enumerates database attachment references before closing the database.
- It creates the portable receipt-key envelope while the active profile database and attachment service are available.
- It closes the active profile session before the encrypted SQLCipher file export, then reopens the profile session after export.
- The existing `ProfileBackupExportCoordinator` assembles and encrypts the backup.
- A native file-save picker is invoked with the `.mmbak` extension and the generated encrypted bytes.
- Progress, cancellation, and error/success status are displayed in the UI.

## Application dependency wiring

`ProfileAccessScope` now exposes the already-created master credential service, SQLCipher database factory, profile database-key envelope store, and registry recovery manager to the export screen. `MyMoneyManagerApp` owns and initializes these shared dependencies.

## Operational behavior

- Export is available only while a profile database is open.
- The master password is verified before any backup assembly starts.
- The separate backup password is used by the existing password-protected backup format and is not stored by the app.
- The profile database is reopened after the database-file copy, including when export fails after the close operation.
- Cancelling the save picker does not claim that a file was saved.

## Limitations and validation

- This is the first UI integration. It has not been exercised on Android or iOS devices.
- The platform file-save picker behavior, destination permissions, and bytes persistence must be verified on both platforms.
- The flow is not a background export and does not provide cloud backup.
- The app still needs a matching restore UI/workflow before users can restore these `.mmbak` files from inside the app.
- Flutter/Dart SDK was unavailable, so tests, analyzer, formatter, Android build, and iOS build were not executed.
