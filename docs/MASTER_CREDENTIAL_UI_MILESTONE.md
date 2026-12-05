# Master Credential Setup and Unlock UI Milestone

## Included
- Master password setup screen with confirmation and visibility controls.
- Existing master password verification screen.
- Minimum-length validation delegated to `MasterCredentialService`.
- Biometric prompt entry when device biometrics are available.
- Fallback navigation to the offline recovery-key screen.
- Animated route transition inherited from the app router and reduced-motion handling.
- Security status copy explicitly distinguishes credential verification from database unlocking.

## Important security boundary
This UI calls the existing PBKDF2-HMAC-SHA256 credential verifier and the platform biometric prompt. A successful password or biometric check does **not** yet unwrap a SQLCipher database key or gate access to the app's routes. The biometric API currently authenticates the user only; no biometric-bound cryptographic key is provisioned in this milestone.

## Not included
- App-wide lock gate / session state.
- Biometric-bound key wrapping in Android Keystore or iOS Keychain.
- Master-password-derived wrapping of per-profile SQLCipher keys.
- Rate limiting, lockout policy, password reset, or recovery-key rotation.
- Native Android/iOS runner configuration and device testing.

## Verification
Source archive integrity was checked after packaging. Flutter build, analyzer, unit tests, and device authentication were not run in this environment.
