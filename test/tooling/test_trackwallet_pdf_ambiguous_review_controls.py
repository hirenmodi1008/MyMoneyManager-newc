\
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

class TrackWalletPdfAmbiguousReviewControlsTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_multiple_amounts_are_explicitly_ambiguous(self):
        source = self.read("lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart")
        self.assertIn("final ambiguous = candidate.amounts.length > 1", source)
        self.assertIn("multiple possible amounts", source)
        self.assertIn("Do not choose one automatically", source)

    def test_review_and_exclude_actions_are_mutually_exclusive(self):
        source = self.read("lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart")
        self.assertIn("opposite.remove(lineNumber)", source)
        self.assertIn("opposite.remove(lineNumber)", source)
        self.assertIn("Mark reviewed", source)
        self.assertIn("Exclude line", source)

    def test_review_counters_and_unmatched_lines_are_visible(self):
        source = self.read("lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart")
        self.assertIn("_reviewedLineNumbers.length", source)
        self.assertIn("_excludedLineNumbers.length", source)
        self.assertIn("Unmatched lines", source)
        self.assertIn("line.reason", source)

    def test_review_state_is_session_only_and_no_finance_write(self):
        source = self.read("lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart")
        docs = self.read("docs/MILESTONE_130_PDF_AMBIGUOUS_LINE_REVIEW_CONTROLS.md")
        self.assertIn("saved securely on this device", source)
        self.assertIn("not imported", source)
        self.assertIn("not persisted", docs)
        self.assertNotIn("TransactionRepository", source)
        self.assertNotIn("MoneyTransactionRecord", source)

    def test_documentation_preserves_pdf_compatibility_limit(self):
        docs = self.read("docs/MILESTONE_130_PDF_AMBIGUOUS_LINE_REVIEW_CONTROLS.md")
        self.assertIn("real TrackWallet PDF sample", docs)
        self.assertIn("No transaction is created", docs)

if __name__ == "__main__":
    unittest.main()
