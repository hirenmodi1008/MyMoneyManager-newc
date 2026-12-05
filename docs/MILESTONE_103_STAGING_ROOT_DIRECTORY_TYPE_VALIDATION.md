# Milestone 103: Staging Root Directory Type Validation

The selected-generation final integrity verifier now checks the normalized staging-root path with `FileSystemEntity.type(..., followLinks: false)` and requires the result to be `FileSystemEntityType.directory`.

This means a missing staging root, a regular file at the staging-root path, or a symbolic link used as the staging root prevents `stagedArtifactsIsolated` from passing. The check is performed before the final report is marked verified.

The check is intentionally described narrowly. It is a path-based no-follow type check, not a descriptor-relative operation. A staging-root replacement after this check remains a theoretical time-of-check/time-of-use race. The existing file-level checks also retain their documented path/open race limitations. This milestone does not enable installation, rollback, deletion, or canonical-file replacement; all destructive capability getters remain false.

## Validation

- Focused Python source-contract tests: 2/2 passed.
- Full Python tooling suite: 527/527 passed.
- Native C++ host tests: 14/14 passed.
- Flutter/Dart tests, analyzer, Android/iOS builds, and physical-device tests: not run unless explicitly reported otherwise.
