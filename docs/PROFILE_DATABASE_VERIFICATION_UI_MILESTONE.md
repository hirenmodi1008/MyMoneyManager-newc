# Profile Database Verification UI Milestone

## Added
- Added `ProfileDatabaseVerificationScreen`.
- Connected the migration dashboard to the verification screen.
- The screen asks for the master password, then invokes `ProfileDatabaseKeyVerifier`.
- Shows read-only verification progress and per-profile outcomes:
  - Verified
  - Missing encrypted key envelope
  - Failed
- Shows summary counts and per-profile error details.
- Uses `SqlCipherProfileDatabaseFactory`; the verifier closes each opened handle.

## Safety
- This screen does not create, migrate, rewrite, or delete databases or key envelopes.
- Archived profiles are included in the scan.
- A failed verification is displayed as failed and is not silently treated as success.

## Validation status
- Source files and ZIP packaging were inspected.
- Flutter SDK was not available in this environment, so `flutter analyze`, unit tests,
  widget tests, and Android/iOS device execution have not been run.
- The SQLCipher integration test still needs to be run on actual Android and iOS builds.
