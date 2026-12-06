# Milestone 205: Backup/Restore Compensation Lifecycle Integration

## Goal

Continue from the latest Milestone 204 project archive and connect the already-reviewed, profile-bound preservation contracts to the recovery UI without enabling destructive restore operations.

## Changes

### 1. Recovery UI now connects the two-phase preservation workflow

After the user authenticates both generations and explicitly chooses one, the UI:
- creates the native durable transaction journal after fresh marker/candidate authentication;
- runs the read-only transaction preflight over both database/receipt generation pairs;
- builds an immutable, digest-bound preservation plan;
- requests the exact phrase `PRESERVE CURRENT DATA <profile-id>` and explicit risk acknowledgement;
- closes all database sessions and verifies no profile database session remains open;
- runs the phase-two gate, which rechecks the marker digest and freshly authenticates/re-fingerprints both candidates;
- invokes the live-generation preservation executor only after the gate succeeds.

### 2. Live-generation preservation is now wired

The production recovery screen uses `NativeDurableCompensationTransactionJournalStore` with `RestoreCompensationLiveGenerationPreservationExecutor`.

The executor:
- stages a byte-for-byte copy of the live encrypted database;
- writes the receipt tree into the versioned `MMMRCPT1` bundle;
- uses native no-replace promotion;
- verifies the staged database and receipt bundle hashes and lengths;
- records write-ahead intent/completion for both preservation operations;
- verifies the database session remains closed and the live source fingerprints remain unchanged.

The screen then reads the journal back and requires the exact five-snapshot sequence: initial prepared snapshot, database preservation intent/completion, and receipt preservation intent/completion.

### 3. Read-only journal discovery after interruption

The recovery screen now scans the native private staging directory for generated compensation transaction journals. It:
- lists only matching generated journal names;
- rejects symlinks and non-regular entries;
- reads journal snapshots through the native no-follow journal store;
- surfaces valid, interrupted and invalid journals as **MANUAL REVIEW REQUIRED**;
- does not retry operations, infer completion from filenames, unlock profiles or delete artifacts;
- handles a missing native bridge/index without suppressing the ordinary restore recovery scan.

### 4. Read-only source fingerprint API

`RestoreCompensationTransactionPreflight.fingerprintGeneration` exposes the existing safe fingerprint calculation for one database/receipt pair. It does not read or mutate the transaction journal and is used by the preservation executor to recheck the live source before and after staging.

## Safety boundary

This milestone enables only preservation copies into app-private staging. It does **not**:
- install the selected generation;
- replace canonical database or receipt paths;
- execute rollback;
- unlock the profile;
- delete recovery artifacts;
- automatically retry interrupted operations.

The independent rollback-readiness verifier still reports `journalDurablyPersisted: false`, so the selected-generation execution approval gate remains blocked. Although native journal creation/read-back and preservation are now wired, actual Android/iOS builds, native compilation, filesystem crash/power-loss testing and device validation are still required before any destructive recovery stage can be enabled.

## Tests and validation

- Focused preservation UI wiring contract tests: **11 passed**.
- Full Python tooling suite: **1,040 passed, 0 failed**.
- Re-run with `PYTHONTRACEMALLOC=5` and `-W always::ResourceWarning`: **0 ResourceWarnings**.
- Added Dart regression test for `fingerprintGeneration`; Dart/Flutter test execution was not possible because `dart` and `flutter` are not available on PATH.
- Dart formatting/analyzer, Android/iOS builds, Kotlin/Swift compilation and real-device crash/power-loss testing remain pending.
- ZIP integrity and final archive metadata are recorded in the release summary.

## Files changed

- `lib/features/profiles/presentation/profile_restore_recovery_screen.dart`
- `lib/core/backup/restore_compensation_transaction_preflight.dart`
- `test/core/backup/restore_compensation_transaction_preflight_test.dart`
- `test/tooling/test_restore_compensation_live_generation_preservation_ui_wiring.py`
- `test/tooling/test_restore_compensation_recovery_screen_generation_choice_ui.py`
- `PROJECT_MASTER_PLAN.md`
- `README.md`
