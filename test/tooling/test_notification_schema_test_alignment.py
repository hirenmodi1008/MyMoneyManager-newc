import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
DART_TEST = ROOT / "test/core/database/finance_schema_migration_test.dart"


class NotificationSchemaTestAlignmentTests(unittest.TestCase):
    def test_dart_schema_tests_assert_current_version_nineteen(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("schema version matches the current v19 schema", source)
        self.assertIn(r"static const version\s*=\s*18\s*;", source)
        self.assertNotIn("schema version is 7", source)
        self.assertNotIn("FinanceSchema.migrate(database, 7, 7)", source)

    def test_dart_migration_test_covers_v9_to_v10(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("upgrade from version 9 rebuilds notification history", source)
        self.assertIn("FinanceSchema.migrate(database, 9, 10)", source)
        self.assertIn("ALTER TABLE notification_operation_log_v10 RENAME TO notification_operation_log", source)


if __name__ == "__main__":
    unittest.main()
