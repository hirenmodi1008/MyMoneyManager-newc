\
# Milestone 130: ambiguous PDF line review controls

## Included
- Multiple monetary tokens on one candidate line are explicitly labelled ambiguous.
- No amount is automatically selected when a line has multiple amounts.
- Each candidate can be marked reviewed or excluded from the current review session.
- Reviewed and excluded statuses are mutually exclusive.
- Review counters are shown above the candidate list.
- Unmatched lines are available in a collapsed section with original line number and rejection reason.

## State and safety
- Review and exclusion states exist only in the current screen session; they are not persisted.
- No transaction is created, modified, or deleted.
- Excluding a line only hides its review priority; it does not alter the extracted PDF text.
- Multiple amounts remain unresolved until a real TrackWallet PDF sample establishes their meaning.

## Validation
Source-contract tests cover ambiguous-line warnings, mutually exclusive review controls, unmatched-line visibility, and the no-import boundary. Flutter/Dart SDK is unavailable; Flutter analyzer/tests, APK build, and device verification remain pending.
