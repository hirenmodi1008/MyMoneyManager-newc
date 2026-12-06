# Milestone 24: Selected Generation Evidence Binding

## Added
- `restore_compensation_selected_generation_evidence_binding.dart` binds the immutable installation plan, preserved-recovery readiness, final integrity report, staged artifact identities, canonical/source paths, and exact five-snapshot preservation journal.
- The binding hashes the latest durable journal snapshot and computes the next `installSelectedReceipts` write-ahead intent in memory.
- The next intent is evidence only. It is not appended or persisted.
- The final integrity report now carries the plan digest, canonical paths, selected source paths, staging directory, and staged file path/length/SHA-256 facts.
- Receipt manifest verification now follows the preservation fingerprint builder's exact UTF-8 convention: `relativePath + NUL + length + NUL + lowercase SHA-256 + LF`.

## Explicitly not implemented
- No journal append or transaction runner call.
- No canonical receipt/database replacement.
- No rollback, profile unlock, or artifact cleanup.
- No automatic crash recovery.

## Validation
- Python source-contract checks: 7/7 passed.
- Dart/Flutter tests, formatter, analyzer, Android/iOS builds, and device power-loss tests were not run because the Flutter/Dart SDK is unavailable in this environment.
