import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_receipt_inventory.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_receipt_inventory_test.dart"


class RestoreRollbackReceiptInventorySnapshotTests(unittest.TestCase):
    def test_expected_records_are_copied_to_unmodifiable_snapshot_before_await(self):
        source = SOURCE.read_text(encoding="utf-8")
        method = source[source.index("Future<bool> matches("):source.index(
            "bool _isCanonicalExpectedInventory"
        )]
        snapshot = method.index("List<RestoreReceiptFileRecord>.unmodifiable(expected.records)")
        first_await = method.index("await build(directory)")
        self.assertLess(snapshot, first_await)
        self.assertIn("expectedSnapshot.records", method)
        self.assertNotIn("expected.records[i]", method)

    def test_dart_behavior_test_mutates_original_list_after_invocation(self):
        test = DART_TEST.read_text(encoding="utf-8")
        self.assertIn(
            "snapshots caller-owned expected records before asynchronous comparison",
            test,
        )
        self.assertIn("final comparison = builder.matches(root, expected);", test)
        self.assertIn("mutableRecords.clear();", test)
        self.assertIn("expect(await comparison, isTrue);", test)


if __name__ == "__main__":
    unittest.main()
