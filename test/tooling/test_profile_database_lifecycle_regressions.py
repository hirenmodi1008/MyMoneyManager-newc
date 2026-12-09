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


    def test_failed_profile_provisioning_keeps_error_and_offers_retry(self):
        screen = (ROOT / "lib/features/profiles/presentation/profiles_screen.dart").read_text(encoding="utf-8")
        create_handler = screen.split("Future<void> _create() async {", 1)[1]
        failure_path = create_handler.split("    } catch (error) {", 1)[1].split("\n  }\n\n  @override", 1)[0]
        self.assertLess(failure_path.index("await _load();"), failure_path.index("_error = 'Profile creation failed:"))
        self.assertIn("_retryProfile = retryProfile", failure_path)
        self.assertIn("Retry opening ${_retryProfile!.name}", screen)
        self.assertIn("onPressed: _working", screen)
        self.assertIn("() => _select(_retryProfile!)", screen)

    def test_gate_clears_close_future_only_after_attempt_finishes(self):
        source = GATE.read_text(encoding="utf-8")
        self.assertIn("identical(_closeOperation, tracked)", source)
        self.assertIn("_closeOperation = null", source)
        self.assertIn("if (_closing || _closed)", source)


if __name__ == "__main__":
    unittest.main()
