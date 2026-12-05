# Profile Migration Dashboard UI Milestone

## Included

- Added a routed migration dashboard accessible from Profiles.
- Dashboard inspects active and archived profiles through the encrypted profile registry.
- Displays counts and per-profile status for legacy-only keys, envelope-only keys, both key forms, and missing keys.
- Requests the master password and verifies it before starting migration.
- Shows sequential migration progress, run summary, errors, and a retry action.
- Retry re-runs the manager's safe scan; already migrated profiles are skipped and profiles without a key are not assigned a new key.
- Includes a warning not to uninstall the previous app or clear secure storage before independent verification.

## Safety and scope

- The dashboard does not create replacement keys for missing keys.
- The migration changes key storage representation only. It does not read or rewrite SQLCipher database files.
- A successful envelope migration is not proof that a database opens successfully. Database-open verification remains a separate required milestone.
- The UI currently uses direct secure-storage-backed service construction. A centralized dependency-injection/provider layer remains future work.

## Verification

- Source ZIP integrity checked separately.
- Flutter formatting, analyzer, unit tests, widget tests, and device tests have not been run in this environment.
