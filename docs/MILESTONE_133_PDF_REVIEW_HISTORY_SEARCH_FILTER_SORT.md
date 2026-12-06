# Milestone 133: PDF review history search, filter, and sort

## Included
- Search by the stored PDF SHA-256 fingerprint. The search accepts partial or full hexadecimal fingerprints.
- Status filters: All, Reviewed, Excluded, and No decisions.
- Sort choices: Newest first, Oldest first, Most reviewed, and Most excluded.
- A visible count reports how many records match the current search and filter.
- An empty-result message appears when no records match.
- Existing delete confirmation and per-record deletion remain available from filtered results.

## Data and privacy
- Search is limited to the fingerprint because the app intentionally does not store original PDF filenames or PDF contents in the review record.
- Search, filtering, and sorting are in-memory presentation operations. They do not rewrite secure-storage records.
- Sorting uses the saved timestamp; legacy entries without timestamps are treated as having no known date.
- The history remains device-local and is not cloud-synced.

## Validation
Source-contract tests cover all four status filters, all four sort modes, partial fingerprint search, result counts, and preservation of deletion controls. Flutter/Dart SDK is unavailable in the environment, so Flutter analysis, APK build, and device UI testing remain pending.
