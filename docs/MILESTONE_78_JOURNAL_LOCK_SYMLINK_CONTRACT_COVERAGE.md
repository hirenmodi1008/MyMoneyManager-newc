# Milestone 78: Journal Lock Symlink Contract Coverage

## Change

Extended the Python source-contract suite so it explicitly checks for the
Dart regression test introduced in Milestone 76:

`journal rejects a symlink lock file without changing its target`

The new contract assertions check that the Dart test:

- targets the transaction journal `.lock` path;
- expects the operation to fail with a filesystem exception;
- confirms the target file content remains unchanged; and
- confirms the symlink still points to the same target.

Also removed a duplicate `copiedDigest` assertion in the existing staging
contract test. No production Dart code changed.

## Why

The Milestone 76 Dart regression test existed, but the Python source-contract
suite did not assert that this protection test remained present. This update
adds a guard against accidental deletion or weakening of that regression
coverage.

## Validation

- Targeted Python contract tests: run and reported separately.
- Full Python tooling unittest suite: run and reported separately.
- Native C++ host suite: run; it does not validate Dart behavior.
- Flutter/Dart tests and analyzer: not run if the SDK is unavailable.
- Android/iOS builds: not run.

## Scope

This milestone adds test coverage for an existing test. It does not change
journal locking, filesystem operations, or production runtime behavior.
