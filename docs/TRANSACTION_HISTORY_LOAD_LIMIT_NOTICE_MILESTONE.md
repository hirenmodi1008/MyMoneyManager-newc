# Transaction History Load Limit Notice Milestone

## Code changes
- Named the transaction history fetch cap as `_historyLoadLimit` (5,000).
- The repository query uses the same named limit.
- When exactly 5,000 records are loaded, the history screen displays an accessible notice that older records may not be included.
- The notice is based on the loaded result count, not a claim that more records definitely exist. It is therefore intentionally phrased as a possibility.

## Validation status
- Checked that the fetch limit and notice use the same constant.
- ZIP archive integrity was checked.
- Dart/Flutter formatter, analyzer, build, and tests were not run because the SDK is unavailable in this environment.
