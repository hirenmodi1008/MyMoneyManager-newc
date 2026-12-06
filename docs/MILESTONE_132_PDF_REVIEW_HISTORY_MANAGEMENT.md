# Milestone 132: PDF review history management

## Included
- A history action is available from the PDF preview app bar.
- The history list reads only secure-storage keys in the dedicated TrackWallet PDF review namespace.
- Each entry shows a shortened SHA-256 fingerprint, reviewed/excluded counts, and last-saved time when available.
- History entries are sorted newest-first when timestamps exist.
- A user must confirm before deleting an individual history record.
- Deletion is restricted to the selected review-state key. The original PDF file and all finance transactions are untouched.
- Read-after-delete verification checks that the selected record is no longer present.
- Deleting the currently open PDF's history also clears its in-memory review counters.

## Compatibility and safety
- Existing Milestone 131 records without a timestamp remain readable and display "Saved date unavailable".
- The secure-storage namespace is narrowly scoped; unrelated secure-storage values are not listed or deleted.
- History is local to the device and is not cloud-synced.
- A history entry identifies a PDF by a shortened content fingerprint, not by its original filename. The PDF itself is not stored.

## Validation
Source-contract tests cover namespace filtering, fingerprint validation, timestamp compatibility, explicit deletion, confirmation UI, and the no-finance-data mutation boundary. Flutter/Dart SDK is not available in this build environment, so Flutter analysis, APK build, and device UI testing remain pending.
