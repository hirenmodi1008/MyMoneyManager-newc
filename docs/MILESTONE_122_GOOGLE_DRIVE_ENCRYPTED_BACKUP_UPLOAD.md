# Milestone 122: Google Drive Encrypted Backup Upload

## Delivered

- Added Google Sign-In 7.2.0 and HTTP 1.6.0 dependencies.
- Added an authenticated Google Drive upload service using the narrow `drive.file` OAuth scope.
- Added a separate **Back up to Google Drive** action to the existing profile backup export screen.
- Reuses the existing encrypted `.mmbak` backup coordinator. The Drive service receives only the completed encrypted archive bytes.
- Uploads the archive into the signed-in user's Drive root with an app-created file name.
- Does not upload master passwords, backup passwords, plaintext database contents, database keys, or decrypted receipts.
- Keeps the existing local export action unchanged.
- Does not store Google access tokens in app preferences or the app's database.

## Google Cloud setup required

The app cannot authenticate until its own OAuth application is configured. This repository does not contain client IDs or signing certificates.

1. Create/select a Google Cloud project.
2. Enable **Google Drive API**.
3. Configure the OAuth consent screen and add the test Google accounts while the app is in testing mode.
4. Create OAuth client credentials for the Android package `com.hirenmodi1008.mymoneymanager` and register the SHA-1 signing fingerprints for each build key.
5. Create a Web application OAuth client ID and supply it to the Android build as:
   `--dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_CLIENT_ID`
6. For iOS, create an iOS OAuth client, configure its URL scheme as required by `google_sign_in`, and supply:
   `--dart-define=GOOGLE_CLIENT_ID=YOUR_IOS_CLIENT_ID`
   The iOS Runner URL scheme configuration is not generated in this milestone.
7. Rebuild the application after OAuth configuration.

Do not commit real OAuth client secrets or private keys. OAuth client IDs are identifiers, not client secrets, but should still be configured per application environment.

## User flow

Profiles → Export active profile backup → enter master password → set and confirm backup password → **Back up to Google Drive** → choose Google account and approve Drive file access.

The resulting `.mmbak` remains encrypted by the existing backup format. The separate backup password is still required during restore.

## Scope and limitations

- This milestone implements a user-initiated upload only.
- It does not implement automatic/scheduled backups, Drive backup listing, download/restore from Drive, deletion, account switching UI, or backup retention policies.
- Uploads are created as ordinary private files in the user's Drive root, not in the hidden `appDataFolder`.
- Google Sign-In configuration and real Drive upload require a configured OAuth project and device testing.
- Flutter/Dart SDK, dependency resolution, analyzer, Android/iOS builds, and live Google account upload were not available in this environment and are not claimed as tested.
