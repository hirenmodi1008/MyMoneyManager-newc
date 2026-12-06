# Recovery Cleanup Timestamp Fractional-Precision Tests

## Actual source change
- Added a regression test to `restore_recovery_marker_reconciler_test.dart`.
- The test checks all supported UTC timestamp fractional-second forms: no fraction and 1 through 6 fractional digits.
- Each timestamp is written into a cleanup-completed marker and passed through the real marker inspection path.
- The test removes each temporary marker before continuing.

## Scope
This milestone adds regression coverage only. It does not change timestamp parsing or cleanup behavior.

## Validation
The source edit was checked for the expected insertion and the project ZIP is checked for archive integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because neither SDK is installed in this environment.
