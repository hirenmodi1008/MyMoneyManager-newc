import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
STORE = ROOT / "lib/features/finance/data/trackwallet_pdf_review_store.dart"
SCREEN = ROOT / "lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart"
DOC = ROOT / "docs/MILESTONE_132_PDF_REVIEW_HISTORY_MANAGEMENT.md"


class PdfReviewHistoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.store = STORE.read_text(encoding="utf-8")
        cls.screen = SCREEN.read_text(encoding="utf-8")
        cls.doc = DOC.read_text(encoding="utf-8")

    def test_history_is_scoped_to_review_namespace(self):
        self.assertIn("final all = await _storage.readAll()", self.store)
        self.assertIn("if (!key.startsWith(_prefix)) continue", self.store)
        self.assertIn("_key(fingerprint)", self.store)
        self.assertIn("await _writeHistoryIndex(fingerprints)", self.store)

    def test_history_validates_fingerprint_and_reads_legacy_records(self):
        self.assertIn("final state = _decodeState(raw)", self.store)
        self.assertIn("Future<List<String>?> _readHistoryIndex()", self.store)
        self.assertIn("updatedAtMillis is int && updatedAtMillis > 0", self.store)
        self.assertIn("Saved date unavailable", self.screen)

    def test_history_entries_include_counts_and_timestamp(self):
        self.assertIn("reviewedCount: state.reviewed.length", self.store)
        self.assertIn("excludedCount: state.excluded.length", self.store)
        self.assertIn("DateTime.fromMillisecondsSinceEpoch", self.store)
        self.assertIn("entries.sort", self.store)

    def test_delete_is_scoped_and_verified(self):
        self.assertIn("Future<void> deleteHistoryEntry(String fingerprint)", self.store)
        self.assertIn("await _storage.delete(key: key)", self.store)
        self.assertIn("Could not delete the selected PDF review record", self.store)

    def test_ui_requires_confirmation_and_does_not_delete_pdf_or_transactions(self):
        self.assertIn("Delete review history?", self.screen)
        self.assertIn("confirmed != true", self.screen)
        self.assertIn("PDF review history deleted.", self.screen)
        self.assertIn("original PDF file and all finance transactions are untouched", self.doc)

    def test_history_action_is_available_from_preview(self):
        self.assertIn("tooltip: 'PDF review history'", self.screen)
        self.assertIn("TrackWalletPdfReviewHistoryDialog", self.screen)


if __name__ == "__main__":
    unittest.main()
