import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
EXECUTOR = ROOT / "lib/core/backup/restore_rollback_executor.dart"
RECONCILER = ROOT / "lib/core/backup/restore_recovery_marker_reconciler.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_compensation_journal_source_test.dart"


class RestoreRollbackCompensationJournalTests(unittest.TestCase):
    def test_durable_intent_is_written_before_compensation(self):
        source = EXECUTOR.read_text(encoding="utf-8")
        catch_start = source.index("} catch (error, stackTrace) {")
        catch_end = source.index("Future<void> attemptCompensation", catch_start)
        intent = source[catch_start:catch_end]
        self.assertIn("restore_compensation_${profileId.value}_$token.json", intent)
        self.assertIn("'status': 'compensation_in_progress'", intent)
        self.assertIn("FileMode.writeOnlyExclusive", intent)
        self.assertIn("flush: true", intent)
        self.assertLess(
            source.index("writeAsString", catch_start),
            source.index("Future<void> attemptCompensation", catch_start),
        )

    def test_successful_compensation_retires_journal_but_failures_preserve_it(self):
        source = EXECUTOR.read_text(encoding="utf-8")
        self.assertIn("if (compensationErrors.isEmpty && compensationJournalCreated)", source)
        self.assertIn("await compensationJournal.delete()", source)
        self.assertIn("RestoreRollbackCompensationException", source)

    def test_startup_reconciler_surfaces_compensation_journal_for_manual_review(self):
        source = RECONCILER.read_text(encoding="utf-8")
        self.assertIn("restore_compensation_", source)
        self.assertIn("compensationNeedsManualReview", source)
        self.assertIn("'compensation_in_progress'", source)
        self.assertIn("64 * 1024 + 1", source)
        self.assertIn("Preserve all artifacts", source)

    def test_dart_source_contract_test_exists(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("compensation intent is persisted before compensation starts", source)
        self.assertIn("startup reconciliation flags an interrupted compensation journal", source)

    def test_dart_runtime_reconciler_tests_cover_safe_and_unsafe_paths(self):
        runtime_test = ROOT / "test/core/backup/restore_rollback_compensation_journal_test.dart"
        source = runtime_test.read_text(encoding="utf-8")
        self.assertIn("interrupted compensation journal requires manual review", source)
        self.assertIn("unsafe journal path is reported invalid and not trusted", source)


if __name__ == "__main__":
    unittest.main()
