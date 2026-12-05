# Milestone 26: Selected Generation Journal Commit Gate

## Added
- `restore_compensation_selected_generation_journal_commit_gate.dart`
- Requires exact typed confirmation: `COMMIT INSTALLATION JOURNAL <profileId>` and explicit risk acknowledgement.
- Requires the selected installation plan, prior evidence binding, append preparation, latest final-integrity report, and matching native journal filename.
- Recomputes the evidence-binding digest.
- Rechecks the final integrity report identity and every positive integrity flag.
- Rehashes the staged database and receipt archive from disk, verifies byte lengths, and checks the staging directory and files without following symlinks.
- Reads the native journal again and checks exact snapshot count, latest snapshot digest, preservation phase/history, and the expected first `installSelectedReceipts` in-flight snapshot.
- Returns a private-constructor authorization limited to one journal append. It does not append.

## Explicitly not implemented
- No native journal append or transaction runner call.
- No canonical receipt/database replacement.
- No rollback, profile unlock, or artifact cleanup.
- No automatic crash recovery.
- The next actual append must still use the native store's expected-previous-snapshot compare-and-append contract. Before any later filesystem install operation, staged files must be reverified again.

## Validation
- Python source-contract checks: 12/12 passed.
- ZIP archive integrity and expected-file inclusion checked.
- Flutter/Dart executables are unavailable here. Dart tests, formatter, analyzer, Android/iOS builds, and device power-loss testing remain unverified.
