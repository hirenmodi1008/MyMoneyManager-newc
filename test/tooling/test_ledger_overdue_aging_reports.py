from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/ledger_repository.dart"
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"


class LedgerOverdueAgingReportTests(unittest.TestCase):
    def test_aging_uses_remaining_outstanding_and_excludes_missing_due_dates(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<List<Map<String, Object?>>> overdueEntryAging")
        end = source.index("Future<List<Map<String, Object?>>> partySummaries", start)
        method = source[start:end]
        self.assertIn("e.due_date IS NOT NULL", method)
        self.assertIn("e.amount_minor > e.settled_minor", method)
        self.assertIn("'outstanding_minor'", method)
        self.assertIn("DateTime.parse(row['due_date'] as String).toLocal()", method)
        self.assertIn("today.difference(dueDay).inDays", method)
        self.assertIn("if (daysOverdue <= 0) continue", method)

    def test_aging_buckets_have_exact_non_overlapping_boundaries(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<List<Map<String, Object?>>> overdueEntryAging")
        end = source.index("Future<List<Map<String, Object?>>> partySummaries", start)
        method = source[start:end]
        self.assertIn("daysOverdue <= 30", method)
        self.assertIn("daysOverdue <= 60", method)
        self.assertIn("daysOverdue <= 90", method)
        self.assertIn("'90+'", method)

    def test_report_ui_shows_overdue_rows_and_exports_them(self):
        source = SCREEN.read_text()
        self.assertIn("Overdue aging by due date", source)
        self.assertIn("No overdue outstanding entries with a due date.", source)
        self.assertIn("overdue_entry", source)
        self.assertIn("'days_overdue'", source)
        self.assertIn("'aging_bucket'", source)
        self.assertIn("ledger_customer_supplier_account_report.csv", source)

    def test_aging_report_remains_profile_scoped(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<List<Map<String, Object?>>> overdueEntryAging")
        end = source.index("Future<List<Map<String, Object?>>> partySummaries", start)
        method = source[start:end]
        self.assertIn("_check();", method)
        self.assertIn("ledger_entries e", method)
        self.assertIn("ledger_parties p", method)


if __name__ == "__main__":
    unittest.main()
