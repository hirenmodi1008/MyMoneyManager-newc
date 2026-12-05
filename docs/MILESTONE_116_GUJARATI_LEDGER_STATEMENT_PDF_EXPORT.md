# Milestone 116: Gujarati Ledger Statement PDF Export and Sharing

## User-facing changes
- Added Export PDF and Share PDF actions to the existing party statement dialog.
- PDF export uses the same currently loaded party statement and date-range filter as the on-screen statement and CSV export.
- The PDF includes bilingual Gujarati/English headings, party name, selected period, activity date, activity type, currency and amount, account, and note.
- Long statements are split into A4 pages with repeated table headings and page numbering.
- Added Noto Sans Gujarati regular and bold font assets with their SIL Open Font License notice.
- Export uses the platform save-file picker. Share PDF opens the platform share sheet through the printing package.
- Empty statements disable both PDF actions.

## Gujarati rendering choice
- Gujarati text is laid out by Flutter's `TextPainter` using the bundled Noto Sans Gujarati font, then each page is embedded as a high-resolution image in the PDF.
- This avoids relying on direct Unicode-to-glyph mapping for Gujarati conjuncts and mark placement.
- Trade-off: PDF pages are image-based. Text in the PDF is not selectable or searchable, although it remains visible at print-oriented resolution.
- The font's character map was checked against the Gujarati headings used by the report; the required sample characters are present. This does not replace a visual device-level rendering test.

## Validation
- PDF export source tests: 5 passed.
- Full Python tooling suite: 574 passed.
- Native C++ host tests: 14 passed.
- Flutter and Dart SDKs were unavailable, so `flutter pub get`, Dart formatting, analyzer, Flutter tests, APK build, share-sheet testing, and device-level PDF visual inspection were not run.

## Dependencies and assets
- Added `pdf` and `printing` Flutter packages.
- Added Noto Sans Gujarati regular and bold font assets under `assets/fonts/`.
- No database schema or ledger accounting changes.
