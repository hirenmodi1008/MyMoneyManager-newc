# Transaction DST Raw Clock Component Validation Milestone

## Why this change was needed
The time picker previously converted its selected hour and minute into a local `DateTime` before validation. On a timezone transition, that constructor may normalize a nonexistent wall-clock time before the validation helper sees it. The original requested components could therefore be lost.

## Code changes
- Added `combineLocalDateAndClock`, which accepts raw hour/minute/second/fraction components.
- Validates component ranges before constructing a local `DateTime`.
- Compares the constructed value back to the raw requested components to detect constructor normalization.
- Updated the time-picker path to pass the picker hour and minute directly, without creating an intermediate `DateTime`.
- Added tests for valid raw components and out-of-range clock values.

## Limitation
Actual daylight-saving gap behavior depends on the runtime device timezone database. This environment does not provide a controllable timezone test harness, so a DST-gap integration test has not been executed.

## Validation status
- Source-level call sites and tests were updated.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
