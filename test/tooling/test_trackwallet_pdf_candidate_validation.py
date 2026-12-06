\
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

class TrackWalletPdfCandidateValidationTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text()

    def test_date_is_validated_as_calendar_date(self):
        source = self.read("lib/features/finance/data/trackwallet_pdf_candidate_analyzer.dart")
        self.assertIn("DateTime(year, month, day)", source)
        self.assertIn("parsed.day != day", source)
        self.assertIn("year < 1900 || year > 2200", source)

    def test_date_digits_are_masked_before_amount_detection(self):
        source = self.read("lib/features/finance/data/trackwallet_pdf_candidate_analyzer.dart")
        self.assertIn("replaceRange(", source)
        self.assertIn("_amountPattern.allMatches(maskedLine)", source)

    def test_amount_normalization_supports_indian_currency_prefixes(self):
        source = self.read("lib/features/finance/data/trackwallet_pdf_candidate_analyzer.dart")
        self.assertIn("₹|INR|Rs", source)
        self.assertIn("replaceAll(',', '')", source)
        self.assertIn("double.tryParse(normalized)", source)
        self.assertIn("value == 0", source)

    def test_screen_shows_raw_and_normalized_amounts_without_import(self):
        source = self.read("lib/features/finance/presentation/trackwallet_pdf_preview_screen.dart")
        self.assertIn("amount.raw", source)
        self.assertIn("amount.normalizedValue", source)
        self.assertNotIn("TransactionRepository", source)
        self.assertNotIn("MoneyTransactionRecord", source)

    def test_docs_describe_heuristic_and_manual_review(self):
        docs = self.read("docs/MILESTONE_129_PDF_CANDIDATE_VALIDATION.md")
        self.assertIn("review-only", docs)
        self.assertIn("Two-digit year interpretation is a heuristic", docs)
        self.assertIn("Multiple amounts on one line remain ambiguous", docs)

if __name__ == "__main__":
    unittest.main()
