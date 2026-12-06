from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"
PUBSPEC = ROOT / "pubspec.yaml"


class LedgerStatementPdfExportTests(unittest.TestCase):
    def test_pdf_dependencies_and_gujarati_font_assets_are_declared(self):
        pubspec = PUBSPEC.read_text()
        self.assertIn("pdf: ^3.11.3", pubspec)
        self.assertIn("printing: ^5.14.2", pubspec)
        self.assertIn("family: NotoSansGujarati", pubspec)
        self.assertIn("assets/fonts/NotoSansGujarati-Regular.ttf", pubspec)
        self.assertIn("assets/fonts/NotoSansGujarati-Bold.ttf", pubspec)

    def test_pdf_uses_flutter_text_layout_for_gujarati_shaping(self):
        source = SCREEN.read_text()
        self.assertIn("import 'dart:ui' as ui;", source)
        self.assertIn("fontFamily: 'NotoSansGujarati'", source)
        self.assertIn("TextPainter(", source)
        self.assertIn("ui.TextDirection.ltr", source)
        self.assertIn("લેજર સ્ટેટમેન્ટ / Ledger Statement", source)
        self.assertIn("વ્યક્તિ / કંપની:", source)

    def test_pdf_renders_paginated_a4_pages_and_statement_fields(self):
        source = SCREEN.read_text()
        start = source.index("Future<Uint8List> _buildStatementPdf(")
        end = source.index("Future<void> _exportStatementPdf(", start)
        method = source[start:end]
        self.assertIn("PdfPageFormat.a4", method)
        self.assertIn("while (rowIndex < tableRows.length)", method)
        self.assertIn("DateFormat(_datePattern)", method)
        self.assertIn("row['account_name']", method)
        self.assertIn("row['note']", method)
        self.assertIn("ui.ImageByteFormat.png", method)
        self.assertIn("pw.MemoryImage(page)", method)
        self.assertIn("partyPainter.height", method)

    def test_pdf_can_be_saved_and_shared(self):
        source = SCREEN.read_text()
        self.assertIn("FilePicker.platform.saveFile(", source)
        self.assertIn("allowedExtensions: const ['pdf']", source)
        self.assertIn("Printing.sharePdf(", source)
        self.assertIn("label: const Text('Export PDF')", source)
        self.assertIn("label: const Text('Share PDF')", source)

    def test_pdf_uses_current_statement_filter_and_disables_empty_export(self):
        source = SCREEN.read_text()
        self.assertIn("rows: rows!", source)
        self.assertIn("fromDate: fromDate", source)
        self.assertIn("throughDate: throughDate", source)
        self.assertGreaterEqual(
            source.count("rows == null || rows!.isEmpty || exporting"), 3
        )


if __name__ == "__main__":
    unittest.main()
