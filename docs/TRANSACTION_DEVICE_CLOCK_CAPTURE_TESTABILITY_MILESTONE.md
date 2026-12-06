# Transaction Device Clock Capture Testability Milestone

## Code changes
- `captureDeviceLocalNow` now accepts an optional clock function for deterministic tests.
- Production behavior remains unchanged: when no clock is supplied, it calls `DateTime.now()` and uses the device's current local timezone.
- Added a deterministic test proving an injected local clock value is returned unchanged.
- Added a test checking the default capture is local (not UTC) and close to the current device clock.

## Scope
This improves testability of the existing Current Time behavior. It does not alter UTC serialization, local display conversion, or timezone handling.

## Validation status
The ZIP archive is checked for structural integrity. Dart/Flutter formatting, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
