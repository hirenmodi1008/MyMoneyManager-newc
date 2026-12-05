# Master Password Rotation UI & App-Wide Integration Milestone

## Implemented

- Added a Change Master Password section to the existing Master Password & Unlock screen.
- UI collects current password, new password, and confirmation; it rejects mismatched confirmation before starting.
- UI delegates rotation to `MasterPasswordRotationCoordinator` and clears all password text controllers after an attempted rotation.
- Added the coordinator to the application-level `ProfileAccessScope`.
- App wiring now creates the rotation service with the same credential store and profile-envelope store used by SQLCipher profile provisioning.
- Coordinator reads the encrypted profile registry including archived profiles and includes every registered profile whose wrapped database-key envelope exists.
- Profile selection and profile creation now invoke pending-rotation recovery before opening/creating a profile database.
- Added coordinator coverage confirming active and archived profiles with key envelopes are included while registry profiles without envelopes are excluded.

## Important scope and limitations

- The registry is the inventory source. The current secure envelope-store interface cannot enumerate orphaned key envelopes that have no matching registry profile. Such orphan cleanup needs a separate reconciliation workflow.
- Recovery is invoked on the application's profile selection and profile creation paths before database open. Any future code path that opens a profile directly must call `recoverBeforeProfileUnlock()` first or be routed through the coordinator.
- The rotation journal is one secure-storage record. Validate platform secure-storage item-size limits for the maximum supported number of profiles before production use.
- Existing SQLCipher database keys and already-created encrypted backup files are unchanged. Only the profile key envelopes and master credential verifier are rotated.
- This is a UI and wiring milestone, not a claim that all device-specific secure-storage failure modes have been validated.

## Verification status

- ZIP archive integrity is checked separately.
- Added coordinator unit test source is included.
- Flutter tests, formatter, analyzer, Android build, and iOS build were not executed because Flutter/Dart SDK is unavailable in this environment.
