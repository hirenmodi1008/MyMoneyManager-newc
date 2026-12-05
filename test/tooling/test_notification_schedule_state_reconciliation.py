import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
COORDINATOR = ROOT / "lib/features/finance/notifications/notification_reconciliation_coordinator.dart"
PLANNER = ROOT / "lib/features/finance/notifications/notification_schedule_planner.dart"


class NotificationScheduleStateReconciliationTests(unittest.TestCase):
    def test_pending_state_is_read_back_after_mutations(self):
        source = COORDINATOR.read_text(encoding="utf-8")
        readback = source.rindex("gateway.pendingIdsForProfile(profileId)")
        schedule_loop = source.index("for (final notification in plan.schedules)")
        cancel_loop = source.index("for (final id in plan.cancellationIds)")
        self.assertGreater(readback, schedule_loop)
        self.assertGreater(readback, cancel_loop)

    def test_reconciliation_compares_missing_and_unexpected_ids(self):
        source = COORDINATOR.read_text(encoding="utf-8")
        self.assertIn("plan.desiredIds.difference(remainingIds)", source)
        self.assertIn("remainingIds.difference(plan.desiredIds)", source)
        self.assertIn("missingIds.isEmpty && unexpectedIds.isEmpty", source)

    def test_mismatch_fails_instead_of_reporting_success(self):
        source = COORDINATOR.read_text(encoding="utf-8")
        mismatch = source.index("if (!verificationPassed)")
        failure = source.index("throw StateError(", mismatch)
        success = source.index("outcome: 'success'", mismatch)
        self.assertLess(failure, success)
        catch_block = source[source.index("} catch (_) {", mismatch):]
        self.assertIn("diagnostics.record(operation: 'reconcile', outcome: 'failed')", catch_block)
        self.assertIn("_journal(profileId, 'reconcile', 'failed')", catch_block)

    def test_verification_uses_profile_scoped_pending_notification_query(self):
        source = COORDINATOR.read_text(encoding="utf-8")
        self.assertGreaterEqual(source.count("pendingIdsForProfile(profileId)"), 2)
        self.assertIn("final remainingIds = await gateway.pendingIdsForProfile(profileId)", source)

    def test_plan_exposes_expected_ids_from_desired_schedules(self):
        source = PLANNER.read_text(encoding="utf-8")
        self.assertIn("Set<int> get scheduledIds", source)
        self.assertIn("schedules.map((item) => item.id).toSet()", source)


if __name__ == "__main__":
    unittest.main()
