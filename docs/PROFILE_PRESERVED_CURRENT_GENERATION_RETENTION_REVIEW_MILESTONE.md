# Profile Preserved Current-Generation Retention Review

## Scope

Adds a read-only authentication step for the database and receipt directory
preserved by a successful previous-generation rollback.

## Eligibility

- The recovery marker must be reconciled as `cleanupCompleted`.
- Both preserved current-generation paths must be present in the marker.
- The profile must be the currently active and unlocked profile.
- The master password must verify.

## Verification

1. Re-read the marker and require its status, profile ID, and both preserved
   paths to match the reviewed marker.
2. Check the preserved database is a regular file and the preserved receipt
   artifact is a real directory without following final-component symlinks.
3. Unwrap the profile database key and read the profile receipt key.
4. Authenticate the preserved SQLCipher database read-only:
   integrity check, foreign-key check, profile ownership, and table counts.
5. Authenticate every receipt referenced by the preserved database using
   AES-GCM and profile/transaction associated data.
6. Display the authenticated receipt count and database verification results.

## Retention behavior

This milestone does not delete, rename, overwrite, or automatically restore
the preserved generation. The result is kept only in screen memory and is
cleared if the verification fails or the screen is recreated. A successful
authentication is evidence that the preserved copy is readable with the
current profile keys; it is not an automatic decision to keep it forever or
delete it. Retention duration and deletion policy remain a separate decision.

## Tests added

- The screen uses the installed profile database and receipt keys.
- Marker paths are re-inspected and final artifact types are checked without
  following symlinks.
- The authentication-only method contains no delete or rename operation.
- The marker card exposes the verification action and authenticated counts.

Flutter/Dart tests and Android/iOS builds have not been run in this environment.
