# Milestone 170: Report PDF, XLSX and Period Export

## Scope

Extend the Reports screen with PDF and Excel workbook export, while retaining
CSV export. All three formats are generated from the same report row snapshot
already assembled by the Reports screen.

## Delivered

- Added `ReportExportService`.
- PDF export uses `pdf` and `printing`-compatible file bytes through the
  existing FilePicker save flow. The PDF is A4 landscape and multi-page.
- PDF font fallback loads the bundled Gujarati Noto Sans fonts and bundled
  Noto Serif Devanagari fonts, plus Helvetica for Latin text.
- XLSX export writes a minimal Office Open XML workbook containing a
  `Financial Report` worksheet. User-controlled text is stored as inline
  strings, XML escaped, and never emitted as formula cells.
- CSV, PDF and XLSX export actions are available from the Reports app bar.
- Added yearly mode and custom inclusive date-range selection. Monthly mode
  remains the default.
- Summary and category queries use the selected interval with an exclusive
  end boundary. The selected end date is converted to the next local midnight
  before UTC conversion, avoiding omission of transactions later on the
  selected final day.
- Report export labels and date-range controls have Gujarati and Hindi entries.

## Financial/data guarantees

- Read-only report generation; no finance records are inserted, edited or
  deleted.
- Amounts remain integer minor units in the source report rows.
- Currency groups remain separate. No currency conversion is performed.
- Existing CSV BOM and spreadsheet-formula protection are retained.
- The report's budget rows continue to show the active budgets loaded by the
  existing report screen (not prorated to a custom date range). They follow
  the existing INR-based budget schema and are not inferred to have another
  currency.

## Validation

- Python tooling/source-contract suite: 826 tests passed in the build
  environment.
- ZIP archive integrity: verified separately when packaging.
- Flutter/Dart analyzer, package resolution, runtime PDF rendering, Excel
  opening in Microsoft Excel/LibreOffice, and Android/iOS device builds remain
  unverified because Flutter/Dart SDK and target applications are unavailable
  in this environment.
- Indic font files are bundled and referenced by the PDF font fallback. Actual
  glyph shaping and line wrapping should be checked on Android and iOS before
  release.
