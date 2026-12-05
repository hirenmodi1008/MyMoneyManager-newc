\
# Milestone 128: PDF transaction-line candidate review

## Included
- Added a conservative line scanner for extracted PDF text.
- A line is flagged only when a supported numeric date and one or more plausible monetary amount strings occur on the same line.
- The preview shows original line number, original text, detected date text, and possible amount strings.
- Lines without a same-line date and amount remain outside the candidate list.
- The UI explicitly labels every candidate as unverified and not imported.

## Safety and compatibility limits
- This is a review aid, not a TrackWallet-specific parser. It does not infer income/expense, currency, account, category, merchant, sign semantics, or transaction identity.
- Date/amount patterns are intentionally limited to common numeric formats and are not proof of correctness.
- Multi-line/wrapped transaction rows, localized date formats, OCR, and PDF tables may not be detected correctly.
- No database writes, automatic transaction creation, or duplicate decisions are performed.
- A real TrackWallet PDF sample is still required before claiming compatibility or enabling import.

## Validation
- Source-contract tests cover the same-line matching boundary, review-only behavior, and UI exposure.
- Flutter/Dart SDK is unavailable in this environment; Dart formatting/analyzer, Flutter tests, APK build, and device verification remain pending.
