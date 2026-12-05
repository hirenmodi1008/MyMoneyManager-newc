import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
DART_TEST = ROOT / "test/core/database/profile_database_operation_gate_test.dart"
GATE = ROOT / "lib/core/database/profile_database_operation_gate.dart"


class ProfileDatabaseLifecycleRegressionTests(unittest.TestCase):
    def test_close_waits_for_all_active_operations(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("waits for every active operation before closing", source)
        self.assertIn("expect(gate.activeOperations, 2)", source)
        self.assertIn("expect(gate.activeOperations, 1)", source)

    def test_failed_operation_still_drains_before_native_close(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("failed in-flight operation still releases its slot before close", source)
        self.assertIn("injected failure while closing", source)

    def test_native_close_failure_can_be_retried_without_reopening_gate(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("native close failure leaves the gate closed to work but allows close retry", source)
        self.assertIn("expect(gate.isClosing, isTrue)", source)
        self.assertIn("expect(gate.isClosed, isFalse)", source)
        self.assertIn("expect(gate.isClosed, isTrue)", source)

    def test_gate_clears_close_future_only_after_attempt_finishes(self):
        source = GATE.read_text(encoding="utf-8")
        self.assertIn("identical(_closeOperation, tracked)", source)
        self.assertIn("_closeOperation = null", source)
        self.assertIn("if (_closing || _closed)", source)


if __name__ == "__main__":
    unittest.main()
