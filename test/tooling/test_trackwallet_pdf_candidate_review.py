\
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

class TrackWalletPdfCandidateReviewTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_candidate_analyzer_requires_date_and_amount_on_same_line(self):
        source = self.read("lib/features/finance/data/trackwallet_pdf_candidate_analyzer.dart")
        self.assertIn("_datePattern.firstMatch(line)", source)
        self.assertIn("_amountPattern.allMatches(maskedLine)", source)
        self.assertIn("dateMatch != null && parsedDate != null && amountMatches.isNotEmpty", source)

    def test_candidate_records_keep_original_line_and_text(self):
        source = self.read("lib/features/finance/data/trackwallet_pdf_candidate_analyzer.dart")
        self.assertIn("lineNumber: index + 1", source)
        self.assertIn("text: line", source)
        self.assertIn("dateText: dateMatch.group(0)!", source)

    def test_screen_marks_candidates_unverified_and_does_not_import(self):
        source = self.read("lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart")
        self.assertIn("Review-only. This line is not imported.", source)
        self.assertIn("Possible transaction lines", source)
        self.assertNotIn("TransactionRepository", source)
        self.assertNotIn("MoneyTransactionRecord", source)

    def test_docs_preserve_unverified_compatibility_boundary(self):
        docs = self.read("docs/MILESTONE_128_TRACKWALLET_PDF_CANDIDATE_REVIEW.md")
        self.assertIn("not a TrackWallet-specific parser", docs)
        self.assertIn("real TrackWallet PDF sample", docs)
        self.assertIn("No database writes", docs)

    def test_previous_pdf_source_has_no_leading_escape_character(self):
        for relative in (
            "lib/features/finance/data/trackwallet_pdf_text_extractor.dart",
            "lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart",
        ):
            self.assertFalse(self.read(relative).startswith("\\\\n"))

if __name__ == "__main__":
    unittest.main()
