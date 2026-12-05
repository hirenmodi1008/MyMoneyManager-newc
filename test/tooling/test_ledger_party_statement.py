from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
REPO = ROOT / "lib/features/finance/data/ledger_repository.dart"
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"


class LedgerPartyStatementTests(unittest.TestCase):
    def test_statement_combines_original_entries_and_settlements(self):
        source = REPO.read_text()
        start = source.index("Future<List<Map<String, Object?>>> partyStatement(")
        end = source.index("Future<List<Map<String, Object?>>> partySummaries()", start)
        method = source[start:end]
        self.assertIn("FROM ledger_entries e", method)
        self.assertIn("FROM ledger_settlements s", method)
        self.assertIn("UNION ALL", method)
        self.assertIn("JOIN ledger_entries e ON e.id = s.entry_id", method)

    def test_statement_is_party_scoped_and_date_filtered_for_both_activity_types(self):
        source = REPO.read_text()
        start = source.index("Future<List<Map<String, Object?>>> partyStatement(")
        end = source.index("Future<List<Map<String, Object?>>> partySummaries()", start)
        method = source[start:end]
        self.assertIn("e.party_id = ?", method)
        self.assertIn("e.entry_date >= ?", method)
        self.assertIn("s.occurred_at >= ?", method)
        self.assertIn("e.entry_date < ?", method)
        self.assertIn("s.occurred_at < ?", method)
        self.assertIn("throughDate.isBefore(fromDate)", method)
        self.assertIn("...args, ...settlementArgs", method)

    def test_statement_order_is_chronological_and_currency_is_preserved(self):
        source = REPO.read_text()
        start = source.index("Future<List<Map<String, Object?>>> partyStatement(")
        end = source.index("Future<List<Map<String, Object?>>> partySummaries()", start)
        method = source[start:end]
        self.assertIn("ORDER BY occurred_at ASC", method)
        self.assertIn("CASE WHEN activity_type = 'entry' THEN 0 ELSE 1 END ASC", method)
        self.assertIn("source_id ASC", method)
        self.assertIn("e.currency_code AS currency_code", method)

    def test_party_summary_opens_statement_and_date_range_filter(self):
        source = SCREEN.read_text()
        self.assertIn("Future<void> _showStatement(Map<String, Object?> party)", source)
        self.assertIn("onTap: () => _showStatement(summary)", source)
        self.assertIn("showDateRangePicker", source)
        self.assertIn("Choose date range", source)
        self.assertIn("All time", source)
        self.assertIn("No activity in this period.", source)


if __name__ == "__main__":
    unittest.main()
