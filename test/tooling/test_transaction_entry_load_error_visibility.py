from pathlib import Path
import unittest


class TransactionEntryLoadErrorVisibilityTest(unittest.TestCase):
    def test_load_error_is_rendered_with_retry_instead_of_empty_form(self):
        source = Path(
            "lib/features/finance/presentation/transaction_entry_screen.dart"
        ).read_text(encoding="utf-8")

        self.assertIn(": _loadError != null", source)
        self.assertIn("_loadError!", source)
        self.assertIn("context.tr('Retry')", source)
        self.assertIn("setState(() => _loading = true);", source)
        self.assertIn("_load();", source)


if __name__ == "__main__":
    unittest.main()
