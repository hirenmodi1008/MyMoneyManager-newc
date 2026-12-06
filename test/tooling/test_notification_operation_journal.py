import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class NotificationOperationJournalTests(unittest.TestCase):
    def test_schema_version_ten_creates_operational_log(self):
        source = (ROOT / "lib/core/database/finance_schema.dart").read_text()
        self.assertIn("oldVersion < 10 && newVersion >= 10", source)
        self.assertIn("CREATE TABLE notification_operation_log", source)
        self.assertIn("oldVersion < 10 && newVersion >= 10", source)

    def test_journal_is_profile_scoped_and_bounded(self):
        source = (ROOT / "lib/features/finance/notifications/notification_operation_journal.dart").read_text()
        self.assertIn("assertProfileOwnership", source)
        self.assertIn("static const _retainedRows = 200", source)
        self.assertIn("ORDER BY id DESC LIMIT ?", source)
        self.assertIn("toUtc().toIso8601String()", source)

    def test_journal_schema_excludes_financial_and_notification_payload(self):
        source = (ROOT / "lib/core/database/finance_schema.dart").read_text()
        start = source.index("CREATE TABLE notification_operation_log")
        end = source.index(");", start)
        table = source[start:end]
        for forbidden in ("amount", "account", "merchant", "payload", "title", "note"):
            self.assertNotIn(forbidden, table.lower())

    def test_coordinator_journals_outcomes_without_blocking_schedule_on_journal_failure(self):
        source = (ROOT / "lib/features/finance/notifications/notification_reconciliation_coordinator.dart").read_text()
        self.assertIn("operationJournal?.record", source)
        self.assertIn("operationJournal?.record", source)
        self.assertIn("_journal(profileId, 'schedule', 'failed'", source)
        self.assertIn("_journal(profileId, 'reconcile', 'success'", source)

    def test_runtime_accepts_optional_persistent_journal(self):
        source = (ROOT / "lib/features/finance/notifications/notification_runtime.dart").read_text()
        self.assertIn("NotificationOperationJournal? operationJournal", source)
        self.assertIn("operationJournal: operationJournal", source)


if __name__ == "__main__":
    unittest.main()
