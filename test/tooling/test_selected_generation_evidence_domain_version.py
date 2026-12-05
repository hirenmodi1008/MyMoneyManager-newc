from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
DOMAIN = "MyMoneyManager.SelectedGenerationFinalIntegrityEvidence.v2"


def frame_fields(fields):
    output = bytearray()
    for field in fields:
        encoded = field.encode("utf-8")
        output.extend(str(len(encoded)).encode("ascii"))
        output.extend(b":")
        output.extend(encoded)
    return bytes(output)


class SelectedGenerationEvidenceDomainVersionTests(unittest.TestCase):
    def test_digest_schema_has_stable_domain_and_version_prefix(self):
        source = (ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart").read_text()
        start = source.index("final canonicalEvidenceFields = [")
        first_field = source.index(DOMAIN, start)
        first_profile = source.index("plan.profileId.value,", start)
        self.assertLess(first_field, first_profile)
        self.assertIn(f"'{DOMAIN}',", source)

    def test_domain_marker_changes_digest_input_even_for_same_payload(self):
        payload = ["profile-1", "plan-digest", "/db/profile.sqlite"]
        unversioned = frame_fields(payload)
        versioned = frame_fields([DOMAIN, *payload])
        self.assertNotEqual(unversioned, versioned)

    def test_dart_source_contract_covers_schema_version(self):
        source = (ROOT / "test/core/backup/restore_compensation_selected_generation_final_integrity_verifier_test.dart").read_text()
        self.assertIn("domain-separates and versions the canonical evidence digest schema", source)


if __name__ == "__main__":
    unittest.main()
