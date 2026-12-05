import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCREEN = ROOT / "lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart"
DOC = ROOT / "docs/MILESTONE_133_PDF_REVIEW_HISTORY_SEARCH_FILTER_SORT.md"


class PdfReviewHistorySearchFilterSortTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.screen = SCREEN.read_text(encoding="utf-8")
        cls.doc = DOC.read_text(encoding="utf-8")

    def test_partial_fingerprint_search_is_available(self):
        self.assertIn("Search by PDF fingerprint", self.screen)
        self.assertIn("entry.fingerprint.toLowerCase().contains(query)", self.screen)
        self.assertIn("onChanged: (value) => setState(() { _searchQuery = value; _currentPage = 0; })", self.screen)

    def test_all_status_filters_are_available(self):
        for label, value in [
            ("All", "all"),
            ("Reviewed", "reviewed"),
            ("Excluded", "excluded"),
            ("No decisions", "empty"),
        ]:
            self.assertIn(f"_filterChip('{label}', '{value}')", self.screen)
        self.assertIn("entry.reviewedCount > 0", self.screen)
        self.assertIn("entry.excludedCount > 0", self.screen)
        self.assertIn("entry.reviewedCount == 0 && entry.excludedCount == 0", self.screen)

    def test_all_sort_modes_are_available(self):
        for value in ["newest", "oldest", "reviewed", "excluded"]:
            self.assertIn(f"value: '{value}'", self.screen)
        self.assertIn("b.reviewedCount.compareTo(a.reviewedCount)", self.screen)
        self.assertIn("b.excludedCount.compareTo(a.excludedCount)", self.screen)

    def test_result_count_and_no_match_message(self):
        self.assertIn("of ${entries.length} records", self.screen)
        self.assertIn("No records match these filters.", self.screen)

    def test_delete_action_is_preserved_for_filtered_records(self):
        self.assertIn("onPressed: () => _deleteEntry(entry)", self.screen)
        self.assertIn("Delete review history?", self.screen)

    def test_search_and_filter_do_not_change_stored_data(self):
        self.assertIn("in-memory presentation operations", self.doc)
        self.assertIn("do not rewrite secure-storage records", self.doc)


if __name__ == "__main__":
    unittest.main()
