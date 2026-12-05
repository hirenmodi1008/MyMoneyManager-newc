import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCREEN = ROOT / "lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart"
DOC = ROOT / "docs/MILESTONE_134_PDF_REVIEW_HISTORY_PAGINATION.md"


class PdfReviewHistoryPaginationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.screen = SCREEN.read_text(encoding="utf-8")
        cls.doc = DOC.read_text(encoding="utf-8")

    def test_page_size_is_limited_to_25(self):
        self.assertIn("static const int _pageSize = 25", self.screen)
        self.assertIn(".take(_pageSize)", self.screen)

    def test_pagination_slices_filtered_results(self):
        self.assertIn("final visibleEntries = _visibleEntries(entries)", self.screen)
        self.assertIn(".skip(startIndex)", self.screen)
        self.assertIn(".take(_pageSize)", self.screen)

    def test_previous_and_next_controls_are_boundary_guarded(self):
        self.assertIn("tooltip: 'Previous page'", self.screen)
        self.assertIn("tooltip: 'Next page'", self.screen)
        self.assertIn("onPressed: safePage == 0", self.screen)
        self.assertIn("onPressed: safePage >= pageCount - 1", self.screen)
        self.assertIn("Page ${safePage + 1} of $pageCount", self.screen)

    def test_search_filter_and_sort_reset_to_first_page(self):
        self.assertIn("_searchQuery = value; _currentPage = 0", self.screen)
        self.assertIn("_statusFilter = value; _currentPage = 0", self.screen)
        self.assertIn("_sortOrder = value; _currentPage = 0", self.screen)

    def test_current_page_is_clamped_when_results_shrink(self):
        self.assertIn("_currentPage.clamp(0, pageCount - 1)", self.screen)

    def test_scope_discloses_secure_storage_read_limitation(self):
        self.assertIn("UI-level pagination", self.doc)
        self.assertIn("still reads the feature's history records", self.doc)


if __name__ == "__main__":
    unittest.main()
