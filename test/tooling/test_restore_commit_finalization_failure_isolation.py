import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
COORDINATOR = ROOT / "lib/core/backup/backup_restore_commit_coordinator.dart"
RECOVERY = ROOT / "lib/core/backup/backup_restore_crash_recovery.dart"


class RestoreCommitFinalizationFailureIsolationTests(unittest.TestCase):
    def test_authenticated_commit_phase_is_journaled_before_cleanup(self):
        source = COORDINATOR.read_text(encoding="utf-8")
        marker = source.index("'live_generation_authenticated'")
        cleanup = source.index("await rollbackReceipts.delete", marker)
        self.assertLess(marker, cleanup)
        self.assertIn("liveGenerationAuthenticated = true;", source[marker:cleanup])

    def test_cleanup_failure_does_not_enter_rollback_after_live_authentication(self):
        source = COORDINATOR.read_text(encoding="utf-8")
        catch = source.index("} catch (error, stackTrace) {")
        guard = source.index("if (liveGenerationAuthenticated) rethrow;", catch)
        rollback = source.index("// Best-effort rollback for failures observed by this process.", guard)
        self.assertLess(guard, rollback)

    def test_startup_inspection_recognizes_authenticated_commit_phase(self):
        source = RECOVERY.read_text(encoding="utf-8")
        phases = source[source.index("const phases = {"):source.index("};", source.index("const phases = {"))]
        self.assertIn("'live_generation_authenticated'", phases)

    def test_recovery_explanation_for_authenticated_phase_forbids_automatic_rollback(self):
        source = RECOVERY.read_text(encoding="utf-8")
        self.assertIn("if (phase == 'live_generation_authenticated')", source)
        self.assertIn("Do not roll back automatically", source)
        self.assertIn("complete cleanup explicitly", source)


if __name__ == "__main__":
    unittest.main()
