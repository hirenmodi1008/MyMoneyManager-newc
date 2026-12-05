import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_filesystem_adapters.dart"
DART_TEST = ROOT / "test/core/backup/restore_compensation_filesystem_adapters_test.dart"


class CompensationFilesystemAdapterTests(unittest.TestCase):
    def test_journal_store_uses_exclusive_creation_and_file_lock(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("FileMode.writeOnlyExclusive", source)
        self.assertIn("FileLock.exclusive", source)
        self.assertIn("await handle.flush()", source)

    def test_journal_is_append_only_and_rejects_partial_tail(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("FileMode.append", source)
        self.assertIn("partial final record", source)
        self.assertNotIn(".delete(", source)
        self.assertNotIn(".rename(", source)

    def test_journal_paths_and_file_types_are_checked_without_following_links(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertGreaterEqual(source.count("followLinks: false"), 4)
        self.assertIn("Transaction journal path escaped its directory", source)
        self.assertIn("Journal lock must be a regular file", source)

    def test_staging_checks_expected_hash_and_length_before_and_after_copy(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("copiedLength != expectedLength", source)
        self.assertIn("copiedDigest != expectedSha256", source)
        self.assertIn("expectedLength: expectedLength", source)
        self.assertIn("expectedSha256: expectedSha256", source)
        self.assertIn("Sha256().newHashSink()", source)

    def test_stager_does_not_promote_or_replace_canonical_files(self):
        source = SOURCE.read_text(encoding="utf-8")
        stager = source[source.index("class VerifiedFileStagingAdapter"):]
        self.assertNotIn(".rename(", stager)
        self.assertNotIn(".delete(", stager)
        self.assertIn("canonical destination path", source)


    def test_runtime_tests_cover_symlinked_journal_lock_file(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn(
            "journal rejects a symlink lock file without changing its target",
            source,
        )
        self.assertIn("profile-1.txn.jsonl.lock", source)
        self.assertIn("expect(await target.readAsString(), sentinel)", source)
        self.assertIn("expect(await lockLink.target(), target.path)", source)

    def test_runtime_tests_cover_append_torn_tail_links_and_integrity(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("appends ordered snapshots", source)
        self.assertIn("partial journal tail is preserved and rejected", source)
        self.assertIn("rejects symlink path as journal file", source)
        self.assertIn("verified staging copies and hashes file without promoting it", source)


    def test_constructor_rejects_unsafe_journal_names(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("isTransactionJournalFileName(", source)
        self.assertIn("maximumStemLength: 128", source)
        self.assertIn("Expected a safe generated transaction filename.", source)

    def test_journal_requires_existing_real_directory(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("Journal directory must already exist as a real directory.", source)
        self.assertIn("rootType != FileSystemEntityType.directory", source)
        self.assertIn("followLinks: false", source)

    def test_journal_lock_is_released_and_handle_closed_on_all_paths(self):
        source = SOURCE.read_text(encoding="utf-8")
        lock_section = source[source.index("Future<T> _withLock"):source.index("@override", source.index("Future<T> _withLock"))]
        self.assertIn("await handle.lock(FileLock.exclusive)", lock_section)
        self.assertIn("await handle.unlock()", lock_section)
        self.assertIn("await handle.close()", lock_section)
        self.assertIn("finally", lock_section)

    def test_journal_creation_uses_exclusive_file_creation_and_flush(self):
        source = SOURCE.read_text(encoding="utf-8")
        create_section = source[source.index("Future<void> createExclusive"):source.index("Future<void> saveDurably")]
        self.assertIn("FileMode.writeOnlyExclusive", create_section)
        self.assertIn("await handle.writeString('${journal.encode()}\\n')", create_section)
        self.assertIn("await handle.flush()", create_section)

    def test_journal_append_validates_immutable_identity(self):
        source = SOURCE.read_text(encoding="utf-8")
        append_section = source[source.index("Future<void> saveDurably"):source.index("Future<List<CompensationTransactionJournal>> readSnapshots")]
        for field in ("profileId", "markerPath", "markerDigest", "choice"):
            self.assertIn(f"previous.{field} != journal.{field}", append_section)
        self.assertIn("Transaction journal identity cannot change between snapshots.", append_section)

    def test_journal_reader_enforces_byte_and_record_limits(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("handle.read(1024 * 1024 + 1)", source)
        self.assertIn("Transaction journal exceeds 1 MiB.", source)
        self.assertIn("lines.length > 256", source)
        self.assertIn("Transaction journal record count is invalid.", source)

    def test_journal_reader_rejects_invalid_utf8_and_partial_final_record(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("utf8.decode(bytes, allowMalformed: false)", source)
        self.assertIn("if (!contents.endsWith('\\n'))", source)
        self.assertIn("partial final record", source)
        self.assertIn("Preserve it for manual recovery.", source)

    def test_journal_snapshot_chain_preserves_identity_and_monotonic_progress(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("current.profileId != first.profileId", source)
        self.assertIn("current.markerPath != first.markerPath", source)
        self.assertIn("current.markerDigest != first.markerDigest", source)
        self.assertIn("current.choice != first.choice", source)
        self.assertIn("current.completedOperations.length <", source)
        self.assertIn("Transaction journal snapshots are inconsistent.", source)

    def test_receipt_metadata_requires_absolute_normalized_stage_path(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("!p.isAbsolute(path)", source)
        self.assertIn("p.normalize(path) != path", source)
        self.assertIn("isStageFileName(", source)
        self.assertIn("RegExp(r'^[0-9a-f]{64}$')", source)

    def test_snapshot_memory_bound_is_fixed_and_documented(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("static const int maximumInMemorySnapshotBytes = 16 * 1024 * 1024;", source)
        self.assertIn("Hard ceiling for in-memory snapshots", source)
        self.assertIn("Larger artifacts must be consumed through [openVerified]", source)

    def test_staging_validates_metadata_before_filesystem_creation(self):
        source = SOURCE.read_text(encoding="utf-8")
        stage = source[source.index("Future<VerifiedStagedFile> stage"):source.index("Future<RandomAccessFile> openVerified")]
        self.assertLess(stage.index("throw ArgumentError"), stage.index("final input = await source.open"))
        self.assertIn("expectedLength < 0", stage)
        self.assertIn("Invalid staged-file identity or expected integrity values.", stage)

    def test_staging_uses_exclusive_destination_and_preserves_failed_evidence(self):
        source = SOURCE.read_text(encoding="utf-8")
        stage = source[source.index("Future<VerifiedStagedFile> stage"):source.index("Future<RandomAccessFile> openVerified")]
        self.assertIn("FileMode.writeOnlyExclusive", stage)
        self.assertIn("A partial staged file is preserved as evidence.", stage)
        self.assertIn("It is never promoted.", stage)

    def test_staging_hashes_the_same_stream_that_it_copies(self):
        source = SOURCE.read_text(encoding="utf-8")
        stage = source[source.index("Future<VerifiedStagedFile> stage"):source.index("Future<RandomAccessFile> openVerified")]
        self.assertIn("copiedHashSink.add(chunk)", stage)
        self.assertIn("await stagedOutput.writeFrom(chunk)", stage)
        self.assertIn("copiedDigest != expectedSha256", stage)
        self.assertIn("openedSourceLength != expectedLength", stage)

    def test_verified_handle_is_rewound_before_being_returned(self):
        source = SOURCE.read_text(encoding="utf-8")
        open_section = source[source.index("Future<RandomAccessFile> openVerified"):source.index("Future<List<int>> readVerifiedBytes")]
        self.assertIn("await handle.setPosition(0)", open_section)
        self.assertIn("keepOpen = true", open_section)
        self.assertIn("return handle", open_section)
        self.assertIn("if (!keepOpen) await handle.close()", open_section)

    def test_verified_snapshot_is_immutable_and_checks_bound_before_read(self):
        source = SOURCE.read_text(encoding="utf-8")
        read_section = source[source.index("Future<List<int>> readVerifiedBytes"):source.index("Future<void> verify")]
        self.assertIn("maximumBytes < 0", read_section)
        self.assertIn("maximumBytes > maximumInMemorySnapshotBytes", read_section)
        self.assertIn("List<int>.unmodifiable(builder.takeBytes())", read_section)
        self.assertIn("length > staged.length || length > maximumBytes", read_section)

    def test_runtime_tests_cover_journal_append_and_partial_tail_regressions(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("file journal store creates exclusively and appends ordered snapshots", source)
        self.assertIn("partial journal tail is preserved and rejected", source)
        self.assertIn("expect(snapshots, hasLength(3))", source)
        self.assertIn("throwsFormatException", source)

    def test_runtime_tests_cover_staging_input_and_destination_rejections(self):
        source = DART_TEST.read_text(encoding="utf-8")
        for case in (
            "staging rejects invalid metadata before creating any artifact",
            "staging rejects a directory source before creating a staged file",
            "staging rejects a symlink or missing destination directory",
            "staging rejects a symlink source without creating a staged file",
            "staging rejects directory and symlink destination collisions without altering targets",
        ):
            self.assertIn(case, source)

    def test_runtime_tests_cover_receipt_revalidation_and_snapshot_integrity(self):
        source = DART_TEST.read_text(encoding="utf-8")
        for case in (
            "verified staging receipt detects later modification",
            "verified staging receipt rejects a replaced symlink path",
            "verified staging supports an empty source with its exact SHA-256",
            "bounded verified read accepts an empty snapshot at a zero-byte limit",
            "verified readers reject same-length staged content tampering",
            "verified readers reject staged files that exceed the receipt length",
            "verified readers reject staged files truncated below receipt length",
        ):
            self.assertIn(case, source)


if __name__ == "__main__":
    unittest.main()
