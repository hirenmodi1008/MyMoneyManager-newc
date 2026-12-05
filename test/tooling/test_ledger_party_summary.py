from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
REPO = ROOT / "lib/features/finance/data/ledger_repository.dart"
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"


class LedgerPartySummaryTests(unittest.TestCase):
    def test_party_summary_aggregates_outstanding_and_settled_by_direction(self):
        source = REPO.read_text()
        self.assertIn("Future<List<Map<String, Object?>>> partySummaries()", source)
        self.assertIn("SUM(CASE WHEN e.direction = 'receivable'", source)
        self.assertIn("SUM(CASE WHEN e.direction = 'payable'", source)
        self.assertIn("AS receivable_outstanding_minor", source)
        self.assertIn("AS payable_outstanding_minor", source)
        self.assertIn("AS received_minor", source)
        self.assertIn("AS paid_minor", source)

    def test_summary_is_scoped_to_active_parties_in_current_profile_database(self):
        source = REPO.read_text()
        method = source[source.index("Future<List<Map<String, Object?>>> partySummaries()"):
                        source.index("Future<List<Map<String, Object?>>> entries(")]
        self.assertIn("_check();", method)
        self.assertIn("WHERE p.is_archived = 0", method)
        self.assertIn("LEFT JOIN ledger_entries e ON e.party_id = p.id", method)
        self.assertIn("GROUP BY p.id, p.name, e.currency_code", method)

    def test_screen_loads_party_summary_and_supports_search(self):
        source = SCREEN.read_text()
        self.assertIn("final partySummaries = await repo.partySummaries();", source)
        self.assertIn("_partySummaries = partySummaries", source)
        self.assertIn("Search person, company or note", source)
        self.assertIn("visibleSummaries", source)
        self.assertIn("visibleEntries", source)

    def test_party_summary_displays_received_paid_and_outstanding(self):
        source = SCREEN.read_text()
        self.assertIn("Party-wise summary", source)
        self.assertIn("_currencyMoney(summary['currency_code'] as String", source)
        self.assertIn("_currencyMoney(summary['currency_code'] as String", source)
        self.assertIn("receivable_outstanding_minor", source)
        self.assertIn("payable_outstanding_minor", source)


if __name__ == "__main__":
    unittest.main()
