# Transaction Attachments & Receipt Management Milestone

## Included
- Added File Picker support for JPG, JPEG, PNG, WEBP, and PDF receipt files.
- Added profile-scoped encrypted attachment service.
- Receipt payloads are encrypted using AES-256-GCM with a fresh 96-bit nonce and transaction/profile-bound additional authenticated data.
- A random 256-bit attachment key is stored in platform secure storage under a profile-specific key name.
- Encrypted files are stored under the app's private documents directory, partitioned by profile and transaction.
- Attachment metadata is stored in the existing `transaction_attachments` table.
- Attachment add/remove audit events are recorded.
- Transaction detail sheet now supports attaching and viewing receipts.
- Image receipts can be decrypted and previewed in-app. PDF bytes remain encrypted at rest; a PDF viewer/export workflow is not included.

## Security and recovery limitations
- The attachment encryption key is stored in Android Keystore-backed secure storage / iOS Keychain through `flutter_secure_storage`, separate from the SQLCipher database key.
- This milestone does not yet include exporting/restoring the attachment key with the offline recovery key or encrypted backup. If secure storage is lost or reset, existing encrypted attachments may become unrecoverable.
- The app-private directory reduces casual access but does not protect against a compromised or unlocked device, rooted/jailbroken OS, malware, or a process-memory compromise.
- Flash storage does not guarantee forensic secure deletion when a receipt is removed.
- File size is limited to 15 MB. Supported types are restricted to JPG/JPEG/PNG/WEBP/PDF.

## Verification
- ZIP integrity checked.
- Flutter build, analyzer, and automated tests were not run because Flutter SDK is unavailable in this environment.
