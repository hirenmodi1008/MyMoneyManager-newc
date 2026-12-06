from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_live_generation_preservation_executor.dart"


class LiveGenerationPreservationExecutorContract(unittest.TestCase):
    def test_requires_phase_two_authorization_and_closed_database_session(self):
        source = SOURCE.read_text()
        self.assertIn("authorization.canBeginPreservation", source)
        self.assertIn("authorization.planSha256 != plan.planSha256", source)
        self.assertIn("isDatabaseSessionClosed", source)

    def test_preserves_database_and_receipts_as_separate_staging_artifacts(self):
        source = SOURCE.read_text()
        self.assertIn("preserveLiveDatabase", source)
        self.assertIn("preserveLiveReceipts", source)
        self.assertIn("_live_db.ready", source)
        self.assertIn("_live_receipts.ready", source)

    def test_uses_no_replace_native_promotion_and_verifies_hashes(self):
        source = SOURCE.read_text()
        self.assertIn("promoteStagedFileNoReplace", source)
        self.assertIn("_sha256File(ready)", source)
        self.assertIn("expectedSha256: plan.liveFingerprint.databaseSha256", source)

    def test_receipt_bundle_has_versioned_framing_and_safe_relative_paths(self):
        source = SOURCE.read_text()
        self.assertIn("MMMRCPT1", source)
        self.assertIn("pathLength", source)
        self.assertIn("fileLength", source)
        self.assertIn("part == '..'", source)
        self.assertIn("receiptManifestSha256", source)

    def test_revalidates_live_sources_and_never_mutates_canonical_files(self):
        source = SOURCE.read_text()
        self.assertIn("final after = await revalidateLiveFingerprint()", source)
        self.assertIn("_same(after, plan.liveFingerprint)", source)
        for forbidden in ("rename(", "delete(", "writeAsBytes("):
            self.assertNotIn(forbidden, source)

    def test_executor_stops_after_preservation_operations(self):
        source = SOURCE.read_text()
        self.assertIn("journal.phase != CompensationTransactionPhase.liveReceiptsPreserved", source)
        self.assertNotIn("installSelectedDatabase", source)
        self.assertNotIn("installSelectedReceipts", source)


if __name__ == "__main__":
    unittest.main()
