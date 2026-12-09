import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FACTORY = ROOT / "lib/core/database/sqlcipher_profile_database_factory.dart"


class ProfileDatabaseRestoreAtomicityContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = FACTORY.read_text(encoding="utf-8")
        start = cls.source.index("Future<void> restoreEncryptedDatabase({")
        end = cls.source.index("/// Exposes the opaque profile database path", start)
        cls.restore = cls.source[start:end]

    def test_rejects_invalid_key_and_missing_or_empty_source(self):
        self.assertIn("databaseKey.length != 32", self.restore)
        self.assertIn("!await source.exists() || await source.length() == 0", self.restore)

    def test_refuses_to_overwrite_unresolved_stage_or_rollback_artifacts(self):
        self.assertIn("if (await stage.exists() || await rollback.exists())", self.restore)
        self.assertIn("A previous interrupted restore needs manual recovery.", self.restore)

    def test_validates_staged_database_before_moving_current_database(self):
        self.assertLess(self.restore.index("await source.copy(stage.path)"),
                        self.restore.index("await target.rename(rollback.path)"))
        self.assertLess(self.restore.index("Restored database belongs to a different profile."),
                        self.restore.index("await target.rename(rollback.path)"))

    def test_probe_connection_is_closed_before_replacing_live_database(self):
        self.assertLess(self.restore.index("await probe.close()"),
                        self.restore.index("await target.rename(rollback.path)"))

    def test_replacement_is_verified_before_rollback_copy_is_deleted(self):
        self.assertLess(self.restore.index("Restored database failed final verification."),
                        self.restore.index("if (await rollback.exists()) await rollback.delete()"))

    def test_failed_replacement_is_removed_and_previous_file_is_restored(self):
        self.assertIn("if (await failed.exists()) await failed.delete();", self.restore)
        self.assertIn("if (await rollback.exists()) await rollback.rename(target.path);", self.restore)

    def test_stage_is_preserved_if_probe_close_fails(self):
        self.assertIn("var preserveStageForRecovery = false;", self.restore)
        self.assertIn("preserveStageForRecovery = true;", self.restore)
        self.assertIn("if (!preserveStageForRecovery && await stage.exists())", self.restore)

    def test_replacement_and_rollback_are_preserved_if_final_probe_close_fails(self):
        self.assertIn("var preserveReplacementAndRollback = false;", self.restore)
        self.assertIn("preserveReplacementAndRollback = true;", self.restore)
        self.assertIn("if (preserveReplacementAndRollback)", self.restore)
        preserve = self.restore.index("if (preserveReplacementAndRollback)")
        destructive = self.restore.index("final failed = File(target.path);")
        self.assertLess(preserve, destructive)
        self.assertIn("replacement and rollback files were preserved", self.restore)

    def test_profile_mutation_gate_is_released_after_close_failure(self):
        self.assertIn("_mutatingProfiles.remove(id);", self.restore)
        self.assertIn("_profileMutations.remove(id);", self.restore)
        self.assertIn("mutationDone.complete();", self.restore)

    def test_restore_rejects_concurrent_open_or_mutation(self):
        self.assertIn("_openHandles.containsKey(id)", self.restore)
        self.assertIn("_openingHandles.containsKey(id)", self.restore)
        self.assertIn("!_mutatingProfiles.add(id)", self.restore)


if __name__ == "__main__":
    unittest.main()
