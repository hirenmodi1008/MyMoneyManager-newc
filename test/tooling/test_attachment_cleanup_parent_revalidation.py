from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / "lib/features/finance/data/encrypted_attachment_service.dart").read_text()


class AttachmentCleanupParentRevalidationTests(unittest.TestCase):
    def test_cleanup_resolves_application_documents_root_again(self):
        start = SOURCE.index("Future<void> _bestEffortDeleteReceiptFile(")
        end = SOURCE.index("Future<void> _ensureRealReceiptDirectory", start)
        block = SOURCE[start:end]
        self.assertIn("getApplicationDocumentsDirectory()", block)

    def test_cleanup_uses_canonical_profile_scoped_path_resolver(self):
        start = SOURCE.index("Future<void> _bestEffortDeleteReceiptFile(")
        end = SOURCE.index("Future<void> _ensureRealReceiptDirectory", start)
        block = SOURCE[start:end]
        self.assertIn("_resolveReceiptFile(", block)
        self.assertIn("relativePath: relative", block)
        self.assertIn("transactionId: parts[2]", block)
        self.assertIn("validated.path != file.path", block)

    def test_cleanup_revalidates_parent_directories_without_following_links(self):
        start = SOURCE.index("Future<File> _resolveReceiptFile(")
        end = SOURCE.index("/// Reads at most the encrypted", start)
        resolver = SOURCE[start:end]
        helper_start = SOURCE.index("Future<void> _bestEffortDeleteReceiptFile(")
        helper_end = SOURCE.index("Future<void> _ensureRealReceiptDirectory", helper_start)
        helper = SOURCE[helper_start:helper_end]
        self.assertIn("FileSystemEntity.type(current, followLinks: false)", resolver)
        self.assertIn("_resolveReceiptFile(", helper)
        self.assertIn("requireLeaf: false", helper)

    def test_cleanup_only_deletes_a_regular_non_link_leaf(self):
        start = SOURCE.index("Future<void> _bestEffortDeleteReceiptFile(")
        end = SOURCE.index("Future<void> _ensureRealReceiptDirectory", start)
        block = SOURCE[start:end]
        self.assertIn("FileSystemEntity.type(validated.path, followLinks: false)", block)
        self.assertIn("FileSystemEntityType.file", block)
        self.assertIn("await validated.delete();", block)

    def test_cleanup_failure_does_not_replace_original_operation_error(self):
        start = SOURCE.index("Future<void> _bestEffortDeleteReceiptFile(")
        end = SOURCE.index("Future<void> _ensureRealReceiptDirectory", start)
        block = SOURCE[start:end]
        self.assertIn("} catch (_) {", block)
        self.assertIn("cleanup is best-effort", block)


if __name__ == "__main__":
    unittest.main()
