# My Money Manager Flutter Foundation

## Decision
The target is Flutter for Android and iOS. Shared product UI and business rules belong in Dart. Platform-specific capabilities remain behind narrow interfaces and native adapters.

## Layers
- `app/`: app composition, theme, navigation.
- `core/`: cross-cutting animation, localization, database, cryptography, backup and platform contracts.
- `features/`: feature-first presentation, application, domain and data modules as each feature is implemented.
- `shared/`: reusable UI components and utilities.
- `android/` and `ios/`: native host projects and platform adapters. Do not assume identical capabilities on both platforms.

## Platform boundary
- Android: Kotlin adapters for Keystore/biometrics, SMS and notification listener (only where permissions and Play policy allow), Glance widget and WorkManager.
- iOS: Swift adapters for Keychain/biometrics, WidgetKit and BackgroundTasks. iOS does not expose general SMS inbox access or third-party app notification interception.
- Shared Dart APIs must expose capability availability instead of pretending both platforms support the same operations.

## Security direction
Use a vetted SQLCipher-compatible SQLite solution on both platforms, separate database/key per profile, Android Keystore and iOS Keychain wrapping, authenticated encryption for files/backups, and platform-specific biometric APIs. Do not ship until key lifecycle, migrations, backup/restore and tamper tests pass on both platforms. The old Kotlin security code is reference material, not proof of cross-platform parity.

## Animation system
Use shared transitions, subtle page fades/slides, animated numeric values, chart transitions, progress feedback and success/error feedback. Respect `MediaQuery.disableAnimationsOf(context)` and avoid animation that delays or obscures financial actions.

## Current milestone scope
This is a UI and architecture foundation preview. Profile data, financial repositories, encryption, widgets, SMS detection, backup and restore are not implemented here. Quick-action controls are intentionally inert until transaction flows are built.


## Backup restore commit coordinator

A verified staged restore can be applied through `BackupRestoreCommitCoordinator`. The caller must close the profile session and stop writers. The coordinator journals phases and retains rollback copies during the operation. Multi-file crash recovery remains a required follow-up; do not treat this as crash-atomic.


## Restore crash recovery inspection

Before opening a profile, startup can inspect pending restore journals with `BackupRestoreCrashRecovery`. Any pending or invalid journal must keep the profile locked for explicit recovery. The scanner is read-only and does not decide which generation to restore.


## Restore recovery decision preflight

`RestoreRecoveryDecisionPlanner` prepares a non-destructive recovery decision. It never modifies data. Previous-generation recovery remains blocked until the rollback receipt path can be safely revalidated and both database and receipts are cryptographically verified.


## Rollback receipt inventory

Recovery preflight can locate the rollback receipt directory from the validated journal. `RestoreRollbackReceiptInventoryBuilder` fingerprints its files for comparison, but fingerprints do not replace AES-GCM receipt authentication or SQLCipher database verification.


## Rollback cryptographic authentication

`RestoreRollbackCryptoAuthenticator` validates the preserved previous-generation SQLCipher database and each database-referenced encrypted receipt without mutating live data. Recovery execution must require `fullyAuthenticated == true` and explicit user confirmation.


## Explicit restore rollback executor

`RestoreRollbackExecutor` applies the previous generation only after explicit confirmation and a fully authenticated report. It preserves the current generation and performs a second verification. The caller must keep the profile locked and reconcile the recovery marker before reopening it.


## Recovery marker reconciliation

`RestoreRecoveryMarkerReconciler` performs read-only validation of rollback completion markers and preservation artifacts. It does not authorize profile unlock or delete artifacts; live database and receipt authentication is still required.


## Verified restore cleanup

`VerifiedRestoreCleanupExecutor` removes only superseded previous-generation artifacts after explicit confirmation and fresh live-generation authentication. It retains the pre-rollback/current-generation copies. The caller must keep the profile locked and supply the exact live SQLCipher path.
