from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "lib/features/finance/data/ledger_repository.dart"
DART_TEST = ROOT / "test/features/finance/data/ledger_repository_declaration_integrity_test.dart"


class LedgerDuplicateDeclarationGuardTests(unittest.TestCase):
    def test_overdue_aging_is_declared_once(self):
        source = LEDGER.read_text()
        declarations = re.findall(
            r"Future<List<Map<String, Object\?>>>\s+overdueEntryAging\s*\(",
            source,
        )
        self.assertEqual(len(declarations), 1)

    def test_overdue_aging_filters_to_dated_positive_outstanding_entries(self):
        source = LEDGER.read_text()
        self.assertIn("e.due_date IS NOT NULL", source)
        self.assertIn("e.amount_minor > e.settled_minor", source)
        self.assertIn("if (daysOverdue <= 0) continue;", source)

    def test_duplicate_declaration_regression_is_covered_by_dart_test(self):
        source = DART_TEST.read_text()
        self.assertIn("declarations.length, 1", source)
        self.assertIn("overdueEntryAging", source)


if __name__ == "__main__":
    unittest.main()
