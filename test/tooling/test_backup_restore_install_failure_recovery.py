import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
DART_TEST = ROOT / "test/core/backup/backup_restore_commit_live_authentication_test.dart"


class BackupRestoreInstallFailureRecoveryTests(unittest.TestCase):
    def test_install_failure_is_injected_and_expected_to_preserve_recovery_state(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("failNextRestore: true", source)
        self.assertIn("Injected database installation failure.", source)
        self.assertIn("database installation failure restores old receipts", source)
        self.assertRegex(
            source,
            r"restore_commit_\$\{profileId\.value\}\.json'\)\s*\.exists\(\)",
        )
        self.assertRegex(
            source,
            r"previous_profile_\$\{profileId\.value\}\.db'\)\s*\.exists\(\)",
        )

    def test_new_restore_test_is_inside_main_test_suite(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertNotIn("\\n}\\n\\n  test('live table-count mismatch", source)
        self.assertTrue(source.rstrip().endswith("}"))
        self.assertEqual(source.count("void main()"), 1)

    def test_old_receipts_are_asserted_restored_after_failed_install(self):
        source = DART_TEST.read_text(encoding="utf-8")
        match = re.search(
            r"test\(\s*'database installation failure restores old receipts(?: and retains recovery artifacts)?'",
            source,
        )
        self.assertIsNotNone(match)
        test_body = source[match.end():]
        self.assertIn("old.enc').exists()", test_body)
        self.assertIn("receipt.enc').exists()", test_body)


if __name__ == "__main__":
    unittest.main()
