# Milestone 123: Google Drive Backup List and Download

## Delivered

- Added Google Drive file listing through the existing authenticated `drive.file` scope.
- Lists app-named, non-trashed `.mmbak` archives, newest first, with pagination.
- Added encrypted backup media download by Drive file ID.
- Added **Restore from Google Drive** to the existing profile backup restore screen.
- The user selects a listed backup, downloads the encrypted bytes, then enters the backup password and master password.
- Downloaded bytes are passed through the same existing archive authentication, manifest/profile checks, portable-key verification, SQLCipher checks, encrypted receipt verification, and restore staging used by local `.mmbak` files.
- The final restore still requires the existing explicit confirmation, second master-password verification, recovery preflight, and restore readiness coordinator.
- Local file picker restore remains available.

## Access boundary

The service continues to request only `https://www.googleapis.com/auth/drive.file`. Drive listing is limited to files available to this app and matching the app's backup filename prefix. This does not grant general access to every file in the user's Drive. Google Drive file listing and media download are performed only after the user starts the restore-from-Drive action.

## Data handling

- The app downloads the encrypted `.mmbak` bytes.
- It does not upload or download plaintext financial records.
- Downloaded content is authenticated before any restore commit.
- Selecting or downloading a backup does not change the live profile database.
- A downloaded archive that is malformed, has the wrong profile ID, or fails cryptographic/integrity checks is rejected by the existing verification path.

## Not included

- Automatic or scheduled backup.
- Automatic backup retention/deletion.
- Background sync.
- iOS OAuth URL-scheme setup.
- Live Google account tests or device verification.

## Validation

Source-contract tests cover listing filters, pagination, media download authorization, reuse of the existing backup verifier, and preservation of explicit restore confirmation. Flutter/Dart SDK, dependency resolution, analyzer, Android/iOS builds, Google OAuth configuration, and live Drive testing were unavailable in this environment and are not claimed as completed.
