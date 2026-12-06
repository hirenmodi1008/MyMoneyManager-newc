from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()


def method_between(start_marker: str, end_marker: str) -> str:
    start = SOURCE.index(start_marker)
    end = SOURCE.index(end_marker, start)
    return SOURCE[start:end]


PORTABLE_IMPORT = method_between(
    "Future<List<int>> decryptPortableKeyEnvelope({",
    "/// Restores a receipt key only when no key exists",
)
RECOVERY_IMPORT = method_between(
    "Future<void> importRecoveryKeyProtectedEnvelope({",
    "List<int> _decodeRecoveryKey(",
)


class ReceiptKeyEnvelopeImportContextBufferCleanupTests(unittest.TestCase):
    def test_portable_import_tracks_hkdf_info_and_aad_buffers(self):
        self.assertIn("List<int>? hkdfInfo;", PORTABLE_IMPORT)
        self.assertIn("List<int>? aad;", PORTABLE_IMPORT)
        self.assertIn("hkdfInfo = utf8.encode('MyMoneyManager/receipt-key-wrap/v1');", PORTABLE_IMPORT)
        self.assertIn("aad = utf8.encode('MMM|receipt-key|v1|${profileId.value}');", PORTABLE_IMPORT)

    def test_portable_import_passes_tracked_context_and_clears_it_in_finally(self):
        self.assertIn("info: hkdfInfo,", PORTABLE_IMPORT)
        self.assertIn("aad: aad,", PORTABLE_IMPORT)
        finally_block = PORTABLE_IMPORT.index("    } finally {")
        cleanup = PORTABLE_IMPORT[finally_block:]
        self.assertIn("hkdfInfo?.fillRange(0, hkdfInfo.length, 0);", cleanup)
        self.assertIn("aad?.fillRange(0, aad.length, 0);", cleanup)

    def test_recovery_import_tracks_and_uses_aad_buffer(self):
        self.assertIn("List<int>? aad;", RECOVERY_IMPORT)
        self.assertIn("aad = utf8.encode('MMM|receipt-recovery|v1|${profileId.value}');", RECOVERY_IMPORT)
        self.assertIn("aad: aad,", RECOVERY_IMPORT)

    def test_recovery_import_clears_aad_on_success_and_failure(self):
        finally_block = RECOVERY_IMPORT.index("    } finally {")
        cleanup = RECOVERY_IMPORT[finally_block:]
        self.assertIn("aad?.fillRange(0, aad.length, 0);", cleanup)
        self.assertIn("recoveryBytes.fillRange(0, recoveryBytes.length, 0);", cleanup)
        self.assertIn("clear?.fillRange(0, clear.length, 0);", cleanup)


if __name__ == "__main__":
    unittest.main()
