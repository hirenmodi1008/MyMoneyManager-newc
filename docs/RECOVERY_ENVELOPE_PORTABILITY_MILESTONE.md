# Recovery Envelope Portability Milestone

## Added
- Export API for the encrypted recovery envelope, suitable for inclusion in a future encrypted backup.
- Import API with format, version, and exact-length validation.
- Atomic temporary-file staging before importing the envelope.
- Existing recovery envelope is never silently overwritten.
- Recovery still authenticates the envelope with AES-256-GCM when the user enters the offline recovery key.
- Tests for export/import between two isolated app-support directories, malformed envelope rejection, and overwrite prevention.

## Important limitations
- This milestone adds portability APIs only. It does not yet connect the envelope to the app's encrypted backup/restore workflow or a system file picker.
- Import structural validation does not prove authenticity. Authenticity is verified only when `recoverWithKey` successfully decrypts and authenticates the envelope.
- The recovery key itself is never included in the envelope or backup.
- Cross-device restoration still requires the matching offline recovery key and a correctly imported envelope.
- No Flutter compilation, Dart tests, or Android/iOS device tests were executed. Source-only, not production-ready.
