from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"
REPO = ROOT / "lib/features/finance/data/ledger_repository.dart"


class LedgerDueDateAndOverdueTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.screen = SCREEN.read_text(encoding="utf-8")
        cls.repo = REPO.read_text(encoding="utf-8")

    def test_new_entry_exposes_optional_due_date_and_clear_action(self):
        self.assertIn("DateTime? dueDate", self.screen)
        self.assertIn("Due date (optional)", self.screen)
        self.assertIn("tooltip:'Clear due date'", self.screen)
        self.assertIn("dueDate:dueDate", self.screen)

    def test_existing_repository_persists_due_date(self):
        method = self.repo.split("Future<void> addEntry(", 1)[1]
        method = method.split("Future<void> settle(", 1)[0]
        self.assertIn("DateTime? dueDate", method)
        self.assertIn("'due_date': dueDate?.toUtc().toIso8601String()", method)

    def test_overdue_requires_past_due_date_and_positive_outstanding(self):
        method = self.screen.split("bool _isOverdue(", 1)[1]
        method = method.split("String _entryDueLabel(", 1)[0]
        self.assertIn("dueValue == null || dueValue.isEmpty", method)
        self.assertIn("if (amount - settled <= 0) return false", method)
        self.assertIn("dueDay.isBefore(today)", method)

    def test_due_date_uses_custom_date_format(self):
        self.assertIn("DateFormat(_datePattern).format(due)", self.screen)
        self.assertIn("DateFormat(_datePattern).format(dueDate!)", self.screen)

    def test_all_four_status_filters_are_wired(self):
        for label, value in [
            ("All", "all"),
            ("Outstanding", "outstanding"),
            ("Overdue", "overdue"),
            ("Settled", "settled"),
        ]:
            self.assertIn(f"('{label}', '{value}')", self.screen)
        self.assertIn("'outstanding' => outstanding > 0", self.screen)
        self.assertIn("'overdue' => _isOverdue(entry)", self.screen)
        self.assertIn("'settled' => outstanding == 0", self.screen)

    def test_due_date_does_not_automatically_settle_or_create_transactions(self):
        method = self.screen.split("bool _isOverdue(", 1)[1]
        method = method.split("Future<void> _addParty(", 1)[0]
        self.assertNotIn("_repo!.settle(", method)
        self.assertIn("A due date is a reminder/status field only", (ROOT / "docs/MILESTONE_136_LEDGER_DUE_DATES_AND_OVERDUE_FILTERS.md").read_text())


if __name__ == "__main__":
    unittest.main()
