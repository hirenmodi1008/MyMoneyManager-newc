from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_transaction_preflight.dart"
SCREEN = ROOT / "lib/features/profiles/presentation/profile_restore_recovery_screen.dart"


class CompensationTransactionPreflightContract(unittest.TestCase):
    def test_journal_snapshot_is_bound_to_explicit_choice_and_marker(self):
        source = SOURCE.read_text()
        self.assertIn("journal.markerDigest != expectedMarkerDigest", source)
        self.assertIn("journal.choice != explicitChoice", source)
        self.assertIn("journal.phase != CompensationTransactionPhase.prepared", source)

    def test_both_authenticated_generation_pairs_are_required(self):
        source = SOURCE.read_text()
        self.assertIn("!live.fullyAuthenticated", source)
        self.assertIn("!preserved.fullyAuthenticated", source)
        self.assertIn("Both complete authenticated generation pairs", source)

    def test_database_and_receipt_fingerprints_are_rechecked(self):
        source = SOURCE.read_text()
        self.assertIn("_fingerprint(", source)
        self.assertIn("_same(liveFingerprint, liveAfter)", source)
        self.assertIn("_same(preservedFingerprint, preservedAfter)", source)
        self.assertIn("receiptManifestSha256", source)

    def test_symlinks_and_special_receipt_entries_are_rejected(self):
        source = SOURCE.read_text()
        self.assertIn("followLinks: false", source)
        self.assertIn("symlink or special entry", source)

    def test_screen_runs_preflight_after_journal_preparation(self):
        screen = SCREEN.read_text()
        self.assertLess(
            screen.index("final report = await coordinator.authorizeAndPrepare("),
            screen.index("final preflight = await RestoreCompensationTransactionPreflight().verify("),
        )
        self.assertIn("Artifact preservation preflight", screen)
        self.assertIn("No preservation, installation, rollback, unlock, or cleanup operation was run.", screen)

    def test_preflight_is_read_only(self):
        source = SOURCE.read_text()
        self.assertIn("It never invokes transaction steps or changes any artifact.", source)
        for forbidden in ("rename(", "delete(", "copy(", "writeAsBytes("):
            self.assertNotIn(forbidden, source)


    def test_preparation_report_and_candidate_count_are_validated(self):
        source = SOURCE.read_text()
        self.assertIn("!preparation.verified", source)
        self.assertIn("preparation.profileId.isEmpty", source)
        self.assertIn("candidates.length != 2", source)
        self.assertIn("Journal preparation or candidate identity is incomplete.", source)

    def test_candidate_kinds_must_form_both_generation_pairs(self):
        source = SOURCE.read_text()
        self.assertIn("byKind[CompensationGenerationKind.liveGeneration]", source)
        self.assertIn("byKind[CompensationGenerationKind.preservedCurrentGeneration]", source)
        self.assertIn("live == null", source)
        self.assertIn("preserved == null", source)

    def test_marker_is_checked_as_regular_file_and_rehashed(self):
        source = SOURCE.read_text()
        self.assertIn("followLinks: false", source)
        self.assertIn("markerType != FileSystemEntityType.file", source)
        self.assertIn("_sha256File(File(preparation.markerPath))", source)
        self.assertIn("Compensation marker changed after journal preparation.", source)

    def test_journal_reader_requires_one_initial_prepared_snapshot(self):
        source = SOURCE.read_text()
        self.assertIn("snapshots.length != 1", source)
        self.assertIn("Expected exactly one initial durable transaction journal snapshot.", source)
        self.assertIn("journal.inFlightOperation != null", source)
        self.assertIn("journal.completedOperations.isNotEmpty", source)

    def test_staging_directory_must_not_overlap_any_candidate_artifact(self):
        source = SOURCE.read_text()
        self.assertIn("_overlaps(stagingPath, live.databasePath!)", source)
        self.assertIn("_overlaps(stagingPath, live.receiptDirectoryPath!)", source)
        self.assertIn("_overlaps(stagingPath, preserved.databasePath!)", source)
        self.assertIn("_overlaps(stagingPath, preserved.receiptDirectoryPath!)", source)
        self.assertIn("Native staging directory overlaps a generation artifact path.", source)

    def test_database_fingerprint_rejects_missing_linked_special_or_empty_database(self):
        source = SOURCE.read_text()
        self.assertIn("dbType != FileSystemEntityType.file", source)
        self.assertIn("receiptsType != FileSystemEntityType.directory", source)
        self.assertIn("Generation database is empty.", source)
        self.assertIn("Generation contains a missing, linked, or special artifact.", source)

    def test_receipt_tree_has_bounded_file_count_and_total_bytes(self):
        source = SOURCE.read_text()
        self.assertIn("files.length > 10000", source)
        self.assertIn("totalBytes > 2 * 1024 * 1024 * 1024", source)
        self.assertIn("Receipt tree exceeds preflight safety limits.", source)

    def test_receipt_manifest_is_sorted_and_hashes_relative_path_length_and_digest(self):
        source = SOURCE.read_text()
        self.assertIn("files.sort((a, b) => p.relative(a.path, from: root.path)", source)
        self.assertIn("utf8.encode('$relative\\u0000$length\\u0000$digest\\n')", source)
        self.assertIn("receiptManifestSha256", source)

    def test_fingerprints_are_rechecked_after_both_complete_scans(self):
        source = SOURCE.read_text()
        self.assertIn("final liveAfter = await _fingerprint(", source)
        self.assertIn("final preservedAfter = await _fingerprint(", source)
        self.assertIn("if (!_same(liveFingerprint, liveAfter) ||", source)
        self.assertIn("A database or receipt artifact changed during preservation preflight.", source)

    def test_runtime_tests_cover_read_only_success_and_choice_authentication_failures(self):
        runtime = (ROOT / "test/core/backup/restore_compensation_transaction_preflight_test.dart").read_text()
        for case in (
            "verifies initial journal and fingerprints both generations read-only",
            "blocks when durable journal choice differs from explicit choice",
            "blocks when either generation is not authenticated",
        ):
            self.assertIn(case, runtime)

    def test_runtime_success_case_asserts_no_candidate_database_bytes_are_changed(self):
        runtime = (ROOT / "test/core/backup/restore_compensation_transaction_preflight_test.dart").read_text()
        self.assertIn("beforeLive", runtime)
        self.assertIn("beforePreserved", runtime)
        self.assertIn("expect(await liveDb.readAsBytes(), beforeLive)", runtime)
        self.assertIn("expect(await preservedDb.readAsBytes(), beforePreserved)", runtime)


if __name__ == "__main__":
    unittest.main()
