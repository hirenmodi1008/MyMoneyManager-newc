import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
STORE = ROOT / "lib/features/finance/data/trackwallet_pdf_review_store.dart"
SCREEN = ROOT / "lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart"
DOC = ROOT / "docs/MILESTONE_131_PDF_REVIEW_STATUS_PERSISTENCE.md"

class PdfReviewPersistenceContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.store = STORE.read_text(encoding="utf-8")
        cls.screen = SCREEN.read_text(encoding="utf-8")
        cls.doc = DOC.read_text(encoding="utf-8")

    def test_hash_fingerprint_is_sha256(self):
        self.assertIn("Sha256().hash(pdfBytes)", self.store)
        self.assertIn("mmm.trackwallet_pdf_review.v1.", self.store)

    def test_store_uses_secure_storage_and_read_after_write(self):
        self.assertIn("FlutterSecureStorage", self.store)
        self.assertIn("await _storage.write", self.store)
        self.assertIn("await _storage.read", self.store)
        self.assertIn("Could not verify saved PDF review decisions", self.store)

    def test_restores_review_state_for_same_pdf(self):
        self.assertIn("_reviewStore.load(fingerprint)", self.screen)
        self.assertIn("savedReview.reviewed", self.screen)
        self.assertIn("savedReview.excluded", self.screen)
        self.assertIn("TrackWalletPdfTextExtractor.maxFileBytes", self.screen)

    def test_decisions_remain_mutually_exclusive_and_bounded(self):
        self.assertIn("reviewed.intersection(excluded).isNotEmpty", self.store)
        self.assertIn("_maxStoredLines", self.store)
        self.assertIn("opposite.remove(lineNumber)", self.screen)

    def test_review_only_boundary_and_local_scope_are_documented(self):
        self.assertIn("not imported", self.screen)
        self.assertIn("does not create, modify, or delete transactions", self.doc)
        self.assertIn("not synced to Google Drive", self.doc)

if __name__ == "__main__":
    unittest.main()
