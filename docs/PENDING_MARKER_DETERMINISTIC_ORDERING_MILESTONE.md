# Pending Marker Deterministic Ordering Milestone

## Changes
- Recovery marker inspection results are now sorted by `markerPath` before being returned.
- This removes reliance on platform-specific directory enumeration order.
- Added a test that creates two pending markers in reverse order and checks the returned order is stable and lexicographic.

## Scope
- This changes presentation/order only. It does not alter marker validation, trust, recovery decisions, or file contents.
- Sorting is by full marker path string, not by timestamp or inferred recovery sequence.

## Validation status
- ZIP archive integrity checked.
- Flutter formatter, analyzer, unit tests, builds, and Android/iOS device tests were not run because the Flutter SDK is unavailable.
