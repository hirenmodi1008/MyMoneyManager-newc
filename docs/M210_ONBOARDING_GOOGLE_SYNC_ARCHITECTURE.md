# M210 Onboarding, Google Identity and Encrypted Sync Architecture

**Status:** User-confirmed product scope; architecture specification only.
**Date:** 2026-12-09
**Project rule:** Continue the existing Flutter repository and M210 PR. Do not restart, redesign unrelated modules, merge the draft PR, or enable destructive restore operations.

## 1. Confirmed product behaviour

All three capabilities are required together:
1. Optional Google identity sign-in.
2. Optional encrypted cloud backup and cross-device sync.
3. Complete offline-first operation without Google.

Google sign-in must never be required to create or unlock a local profile. A user can skip Google during onboarding, use the app offline, and connect a Google account later. Disconnecting Google must not delete local data or make local unlock impossible.

The local Master Password remains a separate local credential. Google OAuth tokens are not Master Passwords, SQLCipher keys, recovery keys, or proof that encrypted finance data can be decrypted.

## 2. Critical security boundary found in current source

The current MasterCredentialService derives and stores a PBKDF2-HMAC-SHA256 verifier (310,000 iterations, 256-bit output, random 256-bit salt). Its source comment explicitly says it verifies a credential only and does not itself encrypt or release database keys.

A separate ProfileKeyEnvelopeService already exists. Source inspection confirms it wraps a 32-byte per-profile SQLCipher key with AES-256-GCM using a PBKDF2-derived wrapping key, binds the profile ID as authenticated data, and supports portable key-envelope export/import using a salted key derivation. Its class comment says the envelope primitive is not yet wired into app-wide unlock. This is important existing work and must be reused and audited, not replaced with a duplicate key system.

Therefore:
- Do not describe the Master Password verifier as the SQLCipher encryption key.
- Preserve and audit the existing per-profile database-key envelope and portable envelope flow before extending it for cloud recovery.
- Google identity/OAuth tokens must never become database keys or key-wrapping secrets.
- Before claiming end-to-end encrypted backup/sync, prove the existing key-envelope lifecycle is integrated correctly into unlock, profile creation, recovery, rotation and multi-device import. Define any additional device/recovery key wrapping without weakening current profile binding.
- The backend must never receive plaintext database keys, Master Passwords, recovery secrets or decrypted finance records.

## 3. Guided first-run sequence

1. **Welcome and language:** explain local-first storage and let the user select Gujarati, Hindi or English.
2. **Google account (optional):** Continue with Google or Skip for now. Explain identity separately from data encryption.
3. **Master Password:** create and confirm a local password, with reliable text editing, show/hide, validation and password-manager autofill.
4. **Recovery setup:** explain the consequence of losing both the password and recovery material. Generate recovery material only after the key-management design exists; display it once, require explicit confirmation, and never send it to the backend.
5. **Biometrics (optional):** offer device biometrics only after local credential/key setup; Skip remains available. Biometrics are a local convenience, not a replacement recovery method.
6. **First profile:** create an isolated Personal or Business profile.
7. **Backup and sync (optional):** explain exactly what is uploaded, obtain explicit opt-in, show connection and last-sync state, and allow the user to defer setup.
8. **First-use guide:** short walkthrough of accounts, income/expense entry, transfers and profile switching.
9. **Dashboard:** enter the normal app.

Existing configured installations must continue to the existing lock screen. If encrypted profile registry data exists but its verifier is missing, retain the recovery-required fail-closed screen. Never send either state through new-user onboarding.

## 4. Google identity integration

Use the existing google_sign_in ^7.2.0 dependency and its current singleton initialization/authentication API. Implement a small interface around the plugin so the UI does not depend directly on Google SDK types.

Requirements:
- Initialize once and handle initialization/authentication errors.
- Support cancellation, no Google account on device, offline/unavailable services, revoked authorization and sign-out.
- Request only scopes required by the selected backend design.
- Store refresh/access credentials using platform secure storage; never log tokens.
- Treat sign-in as an identity assertion to the app backend, not as authorization to upload all local data.
- Do not add a decorative or fake Google button before OAuth client IDs and package/signing configuration are supplied and verified.
- Android needs correct package name and debug/release signing SHA-1 registration. iOS needs the correct OAuth client configuration and reversed-client-ID URL scheme.

## 5. Encrypted backup and sync architecture

Google Sign-In does not provide a finance-data sync service. A separate authenticated backend/API is required.

Minimum security model:
- Generate a cryptographically random DEK per profile. Do not reuse one profile's DEK for another profile.
- Encrypt backup/sync payloads on the device with authenticated encryption and unique nonces. Bind profile ID, schema/version and object identity as authenticated metadata.
- Wrap the DEK for each authorized device using a device-protected key. Provide a separately designed user-held recovery secret/key-wrap path for new-device recovery.
- Backend stores ciphertext, wrapped key envelopes, opaque version metadata and account ownership metadata only. It must not hold plaintext DEKs or recovery secrets.
- Master Password verification and DEK recovery/unlock are distinct flows. A password reset must not silently replace encryption keys or destroy access to existing data.
- Use authenticated, versioned operations and idempotency keys. Queue changes offline and retry safely.
- Detect concurrent edits and present a conflict-resolution path. Never silently replace a newer local or remote financial ledger.
- Validate downloaded ciphertext, authentication tags, profile binding, schema version and integrity before applying any data.
- Explicitly handle disconnect, account deletion, export, remote backup deletion, device revocation and recovery.
- No cloud upload before explicit opt-in. No background sync while consent is disabled.
- Keep local database writes transactional and profile-isolated.

## 6. Required test matrix

### Onboarding UI
- Welcome and language selection; navigation forward/back.
- Google Continue, Skip, cancellation, failure and retry.
- Offline first-run with no Google account.
- Master Password mismatch, too-short password, keyboard Backspace/retype, selection/composing text, show/hide and autofill.
- Recovery display/confirmation, cancellation and safe resume.
- Biometric available, unavailable, denied, cancelled and skipped.
- First-profile create, validation, back navigation and duplicate submission.
- Backup/sync consent accepted, declined and deferred.
- App restart at every persisted onboarding boundary.

### Existing-user/data protection
- Configured installation still opens existing lock screen.
- Encrypted registry without verifier still opens recovery-required state.
- No onboarding step may overwrite or reinitialize existing encrypted profile data.

### Google and sync
- Expired/revoked token, account mismatch, cancellation, network loss and backend unavailable.
- No token or plaintext key in logs/storage outside secure storage.
- Ciphertext tampering, wrong profile ID, wrong key, nonce/tag failure and unsupported schema.
- Duplicate/reordered/offline retry operations.
- Concurrent edits and conflict resolution.
- Device revocation and account disconnect do not delete local data.
- Recovery on a second device using the user-held recovery path.

## 7. Implementation order and hard gates

1. Audit app router, profile creation completion callback, localization facilities and secure-storage abstractions. Preserve existing fresh/configured/recovery-required routing.
2. Build and test the guided onboarding shell and navigation without introducing a fake Google action or claiming sync exists.
3. Integrate Google identity behind an interface after valid Android/iOS OAuth configuration is available.
4. Implement and independently review per-profile DEK/key-wrap/recovery lifecycle before any cloud backup.
5. Implement authenticated backend sync, ciphertext-only storage, offline queue and conflict handling.
6. Add end-to-end tests, Android/iOS builds and physical-device validation.

Do not enable cloud sync or label it end-to-end encrypted until the key lifecycle, backend contract, negative tests and recovery tests all pass. Do not merge the M210 PR until its separate restore-durability gates pass.

## 8. Current verification status

This document is an architecture decision and acceptance specification, not an implementation or test result. The latest source inspection confirms the password verifier is not itself a database encryption key. Flutter/Dart tests, Android/iOS builds and Pixel device keyboard testing remain unverified.
## 9. Additional source audit: recovery and biometrics are not yet full-profile unlock

Direct inspection of RegistryRecoveryManager confirms that the current 43-character offline recovery secret encrypts and restores only the encrypted profile-registry key. Its recovery envelope is a separate `profile_registry.recovery` file. This recovery key does not, by itself, unwrap any per-profile SQLCipher database key.

Per-profile SQLCipher keys are separately wrapped by ProfileKeyEnvelopeService under the Master Password-derived wrapping key. Portable database-key envelope export/import exists, but it requires the matching Master Password and is not the same thing as the registry recovery key.

Therefore the onboarding must not label the existing registry recovery key as a universal app/profile recovery key. Before promising full new-device recovery, define and test a user-held recovery mechanism that can recover both (a) the registry encryption key and (b) each required profile database key, without giving the backend plaintext keys. The two recovery materials may be presented as one carefully designed recovery package only after the cryptographic format and lifecycle are implemented and tested. Existing recovery envelopes must not be silently replaced.

Direct inspection of BiometricAuthService and MasterCredentialScreen confirms that biometrics currently report device authentication status only. The master credential screen explicitly states that secure database-key unlocking is not connected. AppSessionManager can mark the UI session unlocked after biometric success, but that alone does not unwrap the SQLCipher key. Therefore onboarding may offer biometrics only with accurate wording until a device-bound key-release design is implemented and audited. Do not claim that fingerprint alone can unlock encrypted finance data.

Current first-launch UI is not yet the requested guided wizard: it shows welcome text and Master Password fields, then routes to `/profiles?firstRun=1`. ProfilesScreen creates the first encrypted profile and then routes directly to Dashboard. Recovery setup, biometric enrollment, Google account, backup/sync consent and first-use guide are not yet integrated into that path. The architecture implementation gate must add explicit step state and safe resume without changing the existing configured-install lock or recovery-required routing.

## 10. Source-traced current flow

- Fresh install: AppSessionGate checks whether a Master Password verifier exists; if not, it checks for an existing encrypted profile registry. Only an empty/fresh target reaches FirstLaunchSetupScreen.
- Master Password: FirstLaunchSetupScreen creates the verifier and unlocks the UI session. It does not create a profile SQLCipher database key.
- First profile: ProfilesScreen creates a registry entry, then MasterPasswordProfileDatabaseProvisioner generates a random 32-byte SQLCipher key, wraps it with ProfileKeyEnvelopeService, creates the encrypted DB and adopts its handle.
- Existing profile: ProfilesScreen asks for the Master Password; ProfileDatabaseSessionController verifies it, unwraps the profile-bound key and opens the SQLCipher database.
- Password rotation: MasterPasswordRotationCoordinator inventories registered profiles and delegates journaled envelope re-wrapping. Recovery of a pending rotation is attempted before profile unlock.
- Registry recovery: RecoveryKeyScreen and RegistryRecoveryManager recover the registry encryption key only; profile database keys remain a separate recovery concern.
- Biometrics: current BiometricAuthService authenticates the device user but does not release or unwrap SQLCipher profile keys.

## 11. Source-traced backup contents versus new-device recovery gap

A further audit of `ProfileBackupExportCoordinator`, `ProfileKeyEnvelopeService`, `ProfileBackupRestoreScreen` and `RecoveryKeyScreen` distinguishes backup completeness from restore-path completeness.

The current encrypted `.mmbak` export assembles:
- the encrypted profile database;
- a portable profile database-key envelope, wrapped from the profile's existing 32-byte SQLCipher key using a PBKDF2-HMAC-SHA256-derived wrapping key and AES-256-GCM, with profile ID bound in AAD;
- a portable encrypted receipt-key envelope;
- the encrypted registry recovery envelope;
- an encrypted profile-registry snapshot;
- encrypted receipt files referenced by that profile.

This is meaningful existing backup material. It does not mean new-device restore is implemented.

Current restore UI is same-installation oriented:
- `_inspectBackup` immediately requires an already active profile ID and asks for both the backup password and Master Password.
- It calls `scope.credentials.verify(masterPassword)`, which requires a locally configured master-credential verifier. A genuinely new installation has no such verifier yet.
- It binds the backup manifest to the currently active profile ID and verifies the registry snapshot using the current registry store/key provider.
- It unwraps the portable DB key and receipt key only after the existing local Master Password verification.
- The current RecoveryKeyScreen `_recover` path calls `recoverWithKey` against a local `profile_registry.recovery` file. It does not import the recovery envelope from a selected `.mmbak` file.
- Although RegistryRecoveryManager has lower-level envelope import and install/recover APIs, the first-run recovery UI does not orchestrate backup selection, recovery-envelope import, registry-key restoration, new local master credential setup, portable profile-key installation, registry snapshot installation, and staged DB validation as one safe new-device workflow.

Therefore, the current `.mmbak` format contains several required ingredients, but the current UI and orchestration do not provide complete new-device recovery. Do not advertise it as verified cross-device restore.

### Required implementation boundary

Build a dedicated new-device restore coordinator and first-run route, not a shortcut through the existing same-device restore screen. It must:
1. Authenticate/decrypt the outer backup using the independent backup password and validate archive limits, manifest, profile identity and all required entries before mutating local state.
2. Import and authenticate the registry recovery envelope using the user's recovery key without overwriting any pre-existing registry key/envelope.
3. Define how a new local Master Password is established and how each portable profile DB/receipt key envelope is rewrapped for that new credential. Never assume the old local verifier exists on the new device.
4. Restore the registry snapshot and profile metadata with profile-ID binding and consistency checks.
5. Stage and verify the encrypted database, SQLCipher integrity, foreign keys, receipt files, and key-to-database ownership before committing.
6. Use a durable journal and rollback-safe commit across registry state, secure-storage envelopes and database files. A partial failure must leave either the old installation unchanged or a recoverable, explicitly reported pending state.
7. Clear transient plaintext keys and staged plaintext data on every success/failure path; never log passwords, recovery secrets, tokens or key bytes.
8. Test clean-install recovery, wrong backup password, wrong recovery key, wrong master password policy, tampered/missing archive entries, profile-ID substitution, duplicate profile IDs, pre-existing local data, interruption at every commit boundary, rollback and successful reopen.

Do not silently reuse the existing same-device restore coordinator if its preconditions assume an already-open profile and installed local credential. Keep the existing restore flow intact until the separate new-device flow is proven by tests.

## 12. Additional new-device restore API audit and transaction gap

A deeper source inspection on 2026-12-09 found that several lower-level APIs needed for a new-device restore already exist. This refines, but does not remove, the orchestration blocker in section 11.

### Existing primitives confirmed in the current M210 branch

- \`RegistryRecoveryManager.decryptRecoveryEnvelope\` authenticates a supplied registry recovery envelope with the user-held recovery key and returns the 32-byte registry key in memory without persisting it. The caller owns and must clear that buffer.
- \`EncryptedFileProfileRegistryStore.verifyProfileEncryptedSnapshotWithKey\` can authenticate the profile-scoped encrypted registry snapshot using that in-memory registry key and check the expected profile ID before secure storage or registry-file mutation.
- \`RegistryRecoveryManager.assertNewDeviceInstallTargetIsEmpty\`, \`importRecoveryEnvelope\`, and \`installAndRecoverOnNewDevice\` provide clean-target checks and first-install registry recovery operations. The last method persists the registry key after importing the envelope; it is not a cross-store transaction.
- \`EncryptedFileProfileRegistryStore.importEncryptedSnapshot\` installs a snapshot only when the registry file does not already exist and the registry key is already present. It validates the snapshot before and after staging and uses an atomic file rename.
- \`EncryptedAttachmentService.decryptPortableKeyEnvelope\` and \`importPortableKeyEnvelope\` support receipt-key recovery using the original Master Password. It also has a distinct recovery-key-protected receipt envelope import API, but the current \`.mmbak\` export coordinator includes the portable receipt-key envelope, not that recovery-key-protected envelope.
- \`ProfileKeyEnvelopeService.unwrapPortableDatabaseKeyEnvelope\` can decrypt a portable SQLCipher key in memory using the original Master Password. \`importPortableDatabaseKeyEnvelope\` then rewraps it into the new device's local profile-key envelope store using the local MasterCredentialStore record.
- \`MasterCredentialService.setMasterPassword\` can create a new local verifier only when none exists. The portable DB-key and receipt-key envelopes are still protected by the password used at backup export. If the user chooses a different new-device Master Password, the existing portable envelopes cannot be opened with that new password. A safe first implementation must either explicitly reuse the original Master Password as the new device's local Master Password, or introduce and review a separate recovery-key-protected DB-key envelope format. Do not silently imply the recovery key can replace the original Master Password.

### Missing atomicity and recovery contract

The existing APIs are individually guarded against overwriting some destinations, but they do not provide a single durable transaction across all restore state. In particular:

- Registry key installation, registry recovery-envelope file installation, registry snapshot installation, master-verifier creation, per-profile DB-key envelope installation, receipt-key installation, database installation and receipt-file installation are separate writes.
- The current registry-key provider interface has no delete/rollback operation. The receipt-key storage interface exposes read/write but no delete operation. Registry snapshot import has no matching transactional rollback API.
- The current profile restore commit journal covers the profile database and receipt directory. It does not journal or compensate registry state and secure-storage key-envelope writes.
- Calling \`installAndRecoverOnNewDevice\` early mutates secure storage and writes the recovery-envelope file before all other restore phases have been proven. Snapshot import and key imports afterward can therefore leave a partially initialized installation if a later operation fails.
- The snapshot preflight method that accepts an in-memory registry key is the correct validation primitive to use before persistence. Do not use the ordinary snapshot verifier on a clean device before the registry key has been installed.

### Required safe implementation sequence

1. Read and validate the complete backup byte-size limits and archive manifest. Authenticate the outer backup password and profile binding before trusting any inner entry.
2. Confirm the destination is genuinely clean without creating keys, credentials, profiles or registry files. Refuse to proceed if any related secure-storage record, registry file, profile DB, receipt directory or pending restore journal exists.
3. Decrypt the registry recovery envelope into a transient registry-key buffer. Use that key to authenticate the registry snapshot in memory and verify that exactly one profile with the expected ID is present. Clear the transient registry-key buffer on every exit path.
4. Authenticate/decrypt the portable database-key and receipt-key envelopes using the original backup-time Master Password. Verify the staged SQLCipher database, foreign keys, profile ownership and every referenced encrypted receipt before changing live state. Keep all decrypted keys transient and clear them on every exit path.
5. Collect explicit user confirmation of the local Master Password choice. For the current envelope format, the first implementation must clearly state that the original Master Password is required and use it to create the new device's local verifier. A changed-password recovery flow requires a separately specified DB-key recovery envelope and is not part of the current format.
6. Add a versioned durable new-device restore journal and explicit rollback capabilities for every mutated destination, including secure-storage registry key, master verifier, per-profile DB-key envelope, receipt key, registry recovery file, registry snapshot, profile DB and receipt directory. Write and fsync the journal before each mutation; persist each completed phase; make restart recovery idempotent.
7. Do not mark the installation usable until the restored registry, keys, database and receipts have all been reopened and authenticated together. On any failure, either restore the original clean target state or leave a documented, recoverable pending journal. Never delete the only remaining recovery material during cleanup.
8. Keep the current same-device restore screen and commit coordinator unchanged until this separate new-device flow has its own negative, interruption, rollback and successful-reopen tests.

### Required tests for the next implementation slice

- Clean-install restore using the original Master Password.
- Wrong backup password, wrong registry recovery key, wrong original Master Password and malformed recovery-key encoding.
- Corrupted or missing required archive entries, oversized archive, duplicate/unsafe entry names and trailing payload bytes.
- Profile-ID substitution across manifest, recovery envelope, registry snapshot, DB-key envelope, receipt-key envelope and SQLCipher metadata.
- Different proposed new Master Password is rejected with a clear explanation until a DB-key recovery envelope exists.
- Existing verifier, registry key, registry snapshot, recovery envelope, DB-key envelope, receipt key, database, receipt directory or pending journal causes a no-overwrite refusal.
- Process interruption after every journal write and every secure-storage/filesystem mutation; restart recovery must be idempotent.
- Rollback leaves no orphaned key or registry file and never destroys pre-existing user data.
- Final database open and encrypted receipt authentication succeed after restore.

This section is a source audit and implementation contract only. No new-device restore coordinator has been implemented or executed by adding this section. Flutter tests, Dart analysis/format, Android/iOS builds and real-device restore validation remain pending.

