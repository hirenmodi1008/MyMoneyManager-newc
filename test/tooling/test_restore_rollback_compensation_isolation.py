import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_rollback_executor.dart"
DART_TEST = ROOT / "test/core/backup/restore_rollback_compensation_isolation_source_test.dart"


class RestoreRollbackCompensationIsolationTests(unittest.TestCase):
    def test_each_compensation_is_attempted_independently(self):
        source = SOURCE.read_text(encoding="utf-8")
        catch_start = source.index("} catch (error, stackTrace) {")
        catch_end = source.index("\n    }\n  }", catch_start)
        compensation = source[catch_start:catch_end]
        self.assertIn("attemptCompensation", compensation)
        self.assertIn("if (rollbackReceiptsInstalled)", compensation)
        self.assertIn("if (currentReceiptsMoved)", compensation)
        self.assertIn("compensationErrors.add(compensationError)", compensation)

    def test_original_and_compensation_errors_are_preserved(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("class RestoreRollbackCompensationException", source)
        self.assertIn("final Object originalError;", source)
        self.assertIn("final List<Object> compensationErrors;", source)
        self.assertIn("Error.throwWithStackTrace(error, stackTrace);", source)
        self.assertIn("Preserve all recovery artifacts and keep the profile locked.", source)

    def test_dart_regression_tests_cover_compensation_isolation(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("rollback compensation attempts are isolated", source)
        self.assertIn("compensation failures preserve original and secondary errors", source)


if __name__ == "__main__":
    unittest.main()
