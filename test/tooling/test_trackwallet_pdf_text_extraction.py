\
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

class TrackWalletPdfTextExtractionTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_pdf_extraction_dependency_and_api_are_declared(self):
        self.assertIn("pdf_text_extract: ^0.0.1", self.read("pubspec.yaml"))
        source = self.read("lib/features/finance/data/trackwallet_pdf_text_extractor.dart")
        self.assertIn("PDFDoc.fromPath(path)", source)
        self.assertIn("await document.text", source)

    def test_extraction_has_resource_limits(self):
        source = self.read("lib/features/finance/data/trackwallet_pdf_text_extractor.dart")
        self.assertIn("20 * 1024 * 1024", source)
        self.assertIn("maxPages = 100", source)
        self.assertIn("2 * 1024 * 1024", source)

    def test_preview_does_not_write_financial_records(self):
        source = self.read("lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart")
        self.assertIn("SelectableText(result.text)", source)
        self.assertIn("Copy extracted text", source)
        self.assertNotIn("TransactionRepository", source)
        self.assertNotIn("MoneyTransactionRecord", source)

    def test_settings_and_router_expose_pdf_preview(self):
        settings = self.read("lib/features/settings/presentation/settings_screen.dart")
        router = self.read("lib/app/router/app_router.dart")
        self.assertIn("Preview TrackWallet PDF text", settings)
        self.assertIn("/transactions/import-trackwallet-pdf", router)
        self.assertIn("TrackWalletPdfPreviewScreen", router)

    def test_docs_state_exact_format_is_unverified(self):
        docs = self.read("docs/MILESTONE_127_TRACKWALLET_PDF_TEXT_EXTRACTION.md")
        self.assertIn("does **not** claim", docs)
        self.assertIn("real export sample", docs)
        self.assertIn("OCR is not included", docs)

if __name__ == "__main__":
    unittest.main()
