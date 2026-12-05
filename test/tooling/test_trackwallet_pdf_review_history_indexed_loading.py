import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
STORE = ROOT / "lib/features/finance/data/trackwallet_pdf_review_store.dart"
DOC = ROOT / "docs/MILESTONE_135_PDF_REVIEW_HISTORY_INDEXED_LOADING.md"


class PdfReviewHistoryIndexedLoadingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.store = STORE.read_text(encoding="utf-8")
        cls.doc = DOC.read_text(encoding="utf-8")

    def test_dedicated_versioned_index_key_exists(self):
        self.assertIn("mmm.trackwallet_pdf_review.index.v1", self.store)
        self.assertIn("'version': 1", self.store)
        self.assertIn("'fingerprints': unique", self.store)

    def test_indexed_path_reads_each_record_without_read_all(self):
        method = self.store.split("Future<List<TrackWalletPdfReviewHistoryEntry>> listHistory()", 1)[1]
        method = method.split("Future<List<String>?> _readHistoryIndex()", 1)[0]
        self.assertIn("_readHistoryIndex()", method)
        self.assertIn("_storage.read(key: _key(fingerprint))", method)
        self.assertIn("if (fingerprints == null)", method)
        self.assertIn("_storage.readAll()", method)
        self.assertIn("A small fingerprint index avoids a", self.store)
        self.assertIn("subsequent opens", self.store)

    def test_legacy_migration_scans_only_feature_namespace(self):
        method = self.store.split("Future<List<TrackWalletPdfReviewHistoryEntry>> listHistory()", 1)[1]
        method = method.split("Future<List<String>?> _readHistoryIndex()", 1)[0]
        self.assertIn("if (fingerprints == null)", method)
        self.assertIn("final all = await _storage.readAll()", method)
        self.assertIn("if (!key.startsWith(_prefix)) continue", method)
        self.assertIn("await _writeHistoryIndex(fingerprints)", method)

    def test_index_validation_rejects_invalid_and_duplicate_fingerprints(self):
        self.assertIn("Saved PDF review history index is invalid.", self.store)
        self.assertIn("Saved PDF review history index has duplicates.", self.store)
        self.assertIn("if (!seen.add(value))", self.store)
        self.assertIn("_key(value)", self.store)

    def test_save_and_delete_maintain_index(self):
        save = self.store.split("Future<void> save(", 1)[1]
        self.assertIn("await _writeHistoryIndex(fingerprints)", save)
        delete = self.store.split("Future<void> deleteHistoryEntry(", 1)[1]
        self.assertIn("await _storage.delete(key: key)", delete)
        self.assertIn("fingerprints.remove(fingerprint)", delete)
        self.assertIn("await _writeHistoryIndex(fingerprints)", delete)

    def test_performance_limitations_are_documented(self):
        self.assertIn("one-time migration", self.doc)
        self.assertIn("does not provide database-grade paging", self.doc)
        self.assertIn("reading each indexed record", self.doc)


if __name__ == "__main__":
    unittest.main()
