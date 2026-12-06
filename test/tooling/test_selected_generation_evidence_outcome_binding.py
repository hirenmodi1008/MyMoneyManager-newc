from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class SelectedGenerationEvidenceOutcomeBindingTests(unittest.TestCase):
    def test_digest_includes_each_verification_outcome_and_archive_expectation(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        start = source.index("final canonicalEvidenceFields = [")
        end = source.index("];", start) + 2
        evidence = source[start:end]
        for item in (
            "authenticatedReceiptArchiveLength.toString()",
            "authenticatedReceiptArchiveSha256",
            "canonicalPathsResolved.toString()",
            "sourceDatabaseVerified.toString()",
            "sourceReceiptsVerified.toString()",
            "stagedDatabaseVerified.toString()",
            "stagedReceiptArchiveVerified.toString()",
            "stagingRootIsDirectory.toString()",
            "stagingRootOutsideCanonicalDirectories.toString()",
            "stagedArtifactsIsolated.toString()",
        ):
            with self.subTest(item=item):
                self.assertIn(item, evidence)

    def test_dart_contract_covers_evidence_outcome_binding(self):
        source = (ROOT / "test/core/backup/restore_compensation_selected_generation_final_integrity_verifier_test.dart").read_text()
        self.assertIn("binds all verification outcomes and authenticated archive expectation into evidence digest", source)


if __name__ == "__main__":
    unittest.main()
