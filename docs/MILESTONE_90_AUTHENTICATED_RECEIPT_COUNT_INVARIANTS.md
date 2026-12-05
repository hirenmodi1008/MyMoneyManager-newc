# Milestone 90: Authenticated Receipt Count Invariants

## Production change
The generation decision planner now validates receipt-count metadata on every report marked fully authenticated. Both the total attachment count and authenticated receipt count must be present, nonnegative, and equal. Invalid authenticated report metadata is rejected before it can be offered as an explicit recovery choice.

This is consistent with the authenticator's success report, which counts referenced attachments and reports how many receipts were authenticated. Unavailable or failed reports are not required to provide successful-authentication counts.

## Tests added
- Missing counts on an authenticated report are rejected.
- Negative authenticated counts are rejected.
- Mismatched attachment and authenticated receipt counts are rejected.

## Safety limits
The planner remains read-only and does not select or execute recovery. Flutter/Dart tests and builds require the Flutter SDK and were not run in this environment. Python source-contract and native C++ host tests do not replace Dart tests, Android/iOS builds, or device testing.
