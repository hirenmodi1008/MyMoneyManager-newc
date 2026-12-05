# Restore Recovery Decision Preflight Milestone

## Added
- Explicit recovery choices: keep the current generation or request restoration of the previous generation.
- Structured readiness states and a user-readable explanation.
- The keep-current path requires current DB and receipt directory presence and mandates fresh cryptographic verification.
- The previous-generation path is blocked when required rollback artifacts are missing.

## Deliberate safety limitation
The current crash-inspection result exposes only whether the receipt rollback directory exists, not its validated path or contents. Therefore this planner intentionally blocks previous-generation restore rather than guessing a path. The next milestone must extend the journal parser to expose a validated rollback receipt path, authenticate the rollback database and receipts, and only then implement an explicit recovery executor.

This component is a preflight planner only. It does not mutate, delete, rename, or overwrite any data. Presence checks do not prove integrity or generation consistency.

## Required integration
- Keep the affected profile locked while a pending restore is unresolved.
- Show both choices only when the app can explain their consequences.
- Require explicit confirmation before any recovery executor is invoked.
- Never clean up journal or rollback files until post-recovery verification succeeds.

## Validation
- ZIP integrity checked.
- Flutter build, analyzer, unit tests and device tests were not run because Flutter SDK is unavailable.
