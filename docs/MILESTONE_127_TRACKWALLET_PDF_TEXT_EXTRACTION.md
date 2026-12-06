\
# Milestone 127: TrackWallet PDF text extraction preview

## Included
- Added `pdf_text_extract` for selectable-text extraction on Android and iOS.
- Added a local PDF extraction service and a settings entry to select, preview, and copy extracted text.
- Limits: 20 MB input file, 100 pages, and 2 MB extracted text.
- The PDF is read locally. No upload or transaction write occurs.

## Compatibility boundary
The public TrackWallet Android listing describes PDF report export but does not publish a stable PDF transaction schema. No actual TrackWallet export file was supplied for this milestone. Therefore this milestone does **not** claim that transaction rows can be reliably identified or imported from TrackWallet PDF reports.

A real export sample is required to validate page layout, date/amount ordering, account names, categories, and multi-line descriptions before implementing transaction extraction. Scanned/image-only PDFs are not supported because OCR is not included.

## Package/API reference
`pdf_text_extract` 0.0.1 documents Android extraction through PdfBox and iOS extraction through PDFKit, using `PDFDoc.fromPath(path)` and `doc.text`:
https://pub.dev/documentation/pdf_text_extract/latest/

## Validation
Source-contract tests cover dependency, safety limits, preview-only behavior, and settings/router integration. Flutter/Dart SDK is not installed in this environment, so Flutter analyze, Dart format, Flutter tests, APK build, and device verification remain pending.
