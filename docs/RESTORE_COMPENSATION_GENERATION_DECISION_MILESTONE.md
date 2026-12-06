# Restore Compensation Generation Comparison and Explicit Decision

This milestone adds a read-only comparison planner for the live and preserved-current
generation authentication reports.

## Behaviour

- Requires exactly one report for each named generation.
- Offers a generation only when its report says the complete database and receipt
  pair passed cryptographic authentication.
- If both pass, presents both as choices. Neither is ranked or preferred.
- If only one passes, exposes only that candidate but still requires an explicit
  user choice. It does not restore it automatically.
- If neither passes, blocks recovery.
- Reports per-table count differences as review evidence only. Different counts
  can reflect legitimate generation changes and do not establish corruption.
- Rejects duplicate generation reports and negative row counts.
- Carries the expected profile ID and compensation marker path into the review
  result so a later execution stage can bind a fresh review to the same context.
- Never moves, deletes, overwrites, unlocks, or executes recovery.

## Required next-stage safeguards

The returned choice is not an execution authorization. Before any future mutation,
the execution stage must verify the same profile and marker, re-read the journal,
re-scan artifact paths, and re-authenticate the candidate pair with freshly
obtained keys. It must also preserve both generations until final verification and
rollback policy is satisfied.

## Validation

Python source-contract tests cover authenticated-choice filtering, explicit choice,
blocked recovery, non-ranking count comparisons, and read-only constraints. Dart
runtime tests are included but require Flutter/Dart SDK execution. Platform builds
and device tests remain pending.
