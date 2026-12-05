import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "lib/core/backup/restore_compensation_transaction_protocol.dart"
DART_TEST = ROOT / "test/core/backup/restore_compensation_transaction_protocol_test.dart"


class CompensationTransactionProtocolTests(unittest.TestCase):
    def test_requires_fresh_authorization_and_profile_binding(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("FreshRecoveryAuthorizationStatus.authorizedForReviewOnly", source)
        self.assertIn("selected.profileId != authorization.profileId", source)
        self.assertIn("selected.markerDigest != authorization.markerDigest", source)

    def test_write_ahead_snapshot_precedes_mutating_callback(self):
        source = SOURCE.read_text(encoding="utf-8")
        runner = source[source.index("class RestoreCompensationTransactionStepRunner"):]
        self.assertLess(runner.index("await store.saveDurably(intent)"), runner.index("await performOperation(operation)"))
        self.assertIn("await store.saveDurably(completed)", runner)
        self.assertIn("await store.createExclusive(journal)", source)

    def test_live_database_and_receipts_must_be_preserved_before_install(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("preserveLiveDatabase", source)
        self.assertIn("preserveLiveReceipts", source)
        self.assertIn("liveReceiptsPreserved", source)
        self.assertIn("installSelectedReceipts", source)

    def test_verification_required_before_completion(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("selectedGenerationVerified", source)
        self.assertIn("Recovery cannot complete before selected-generation verification", source)
        self.assertIn("Rollback cannot complete before restored-live verification", source)

    def test_unknown_inflight_operation_blocks_automatic_resume(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("in-flight journal and must block automatic resume", source)
        self.assertIn("manualRecoveryRequired", source)

    def test_no_unlock_or_artifact_cleanup_before_verified_completion(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("bool get permitsArtifactCleanup => false", source)
        self.assertIn("bool get permitsProfileUnlock", source)
        self.assertNotIn(".rename(", source)
        self.assertNotIn(".delete(", source)

    def test_runtime_tests_cover_wal_order_crash_and_rollback_guard(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("write-ahead intent is persisted before operation callback", source)
        self.assertIn("crash-like operation failure leaves write-ahead intent in journal", source)
        self.assertIn("rollback cannot begin until both live resources are preserved", source)
        self.assertIn("tampered journal operation history is rejected", source)


    def test_journal_decode_enforces_encoded_size_and_exact_schema(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("encoded.length > 16 * 1024", source)
        self.assertIn("Transaction journal exceeds 16 KiB.", source)
        self.assertIn("decoded.length != 9", source)
        self.assertIn("Transaction journal shape is invalid.", source)

    def test_journal_decode_validates_profile_marker_and_digest_identity(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn(r"^[A-Za-z0-9_-]{1,128}$", source)
        self.assertIn("!p.isAbsolute(marker)", source)
        self.assertIn(r"^[0-9a-f]{64}$", source)
        self.assertIn("Transaction journal identity is invalid.", source)

    def test_journal_decode_rejects_unknown_enum_and_non_string_operations(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("Unknown journal enum value.", source)
        self.assertIn("if (item is! String)", source)
        self.assertIn("Invalid operation entry.", source)

    def test_journal_history_requires_forward_operations_in_order(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("const forward = [", source)
        self.assertIn("forward.take(forwardCount)", source)
        self.assertIn("Transaction journal operation history is out of order.", source)

    def test_journal_history_validates_rollback_sequence_and_preservation_prerequisite(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("const rollback = [", source)
        self.assertIn("rollbackOps.length > rollback.length", source)
        self.assertIn("(rollbackOps.isNotEmpty && forwardCount < 2)", source)
        self.assertIn("Transaction rollback history is invalid.", source)

    def test_journal_history_binds_inflight_operation_to_phase(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("In-flight operation does not match journal phase.", source)
        self.assertIn("_nextOperation(phase) != inFlightOperation", source)
        self.assertIn("completedOperations.contains(inFlightOperation)", source)

    def test_journal_error_code_and_recovery_phase_require_valid_error(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn(r"^[A-Z0-9_]{1,64}$", source)
        self.assertIn("Transaction error code is invalid.", source)
        self.assertIn("Recovery-required journal has no error code.", source)

    def test_journal_phase_must_match_completed_history(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("Transaction phase does not match completed operation history.", source)
        self.assertIn("final expectedPhase = completedOperations.isEmpty", source)

    def test_completed_journal_requires_a_verification_operation(self):
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("Completed journal has no successful verification step.", source)
        self.assertIn("CompensationTransactionOperation.verifySelectedGeneration", source)
        self.assertIn("CompensationTransactionOperation.verifyRestoredLiveGeneration", source)

    def test_runner_persists_completion_only_after_operation_succeeds(self):
        source = SOURCE.read_text(encoding="utf-8")
        runner = source[source.index("class RestoreCompensationTransactionStepRunner"):]
        self.assertLess(runner.index("await performOperation(operation)"), runner.index("await store.saveDurably(completed)"))
        self.assertIn("final intent = journal.begin(operation)", runner)

    def test_prepare_rejects_non_authenticated_or_mismatched_authorization(self):
        source = SOURCE.read_text(encoding="utf-8")
        prepare = source[source.index("CompensationTransactionJournal prepare"):source.index("Future<CompensationTransactionJournal> createAndPersist")]
        for check in (
            "selected.fullyAuthenticated",
            "selected.profileId != authorization.profileId",
            "selected.markerDigest != authorization.markerDigest",
            "authorization.markerPath.trim().isEmpty",
            "authorization.choice == null",
        ):
            self.assertIn(check, prepare)

    def test_runtime_tests_cover_invalid_order_crash_and_review_only_guards(self):
        source = DART_TEST.read_text(encoding="utf-8")
        for case in (
            "out-of-order operation is rejected",
            "crash-like operation failure leaves write-ahead intent in journal",
            "manual recovery state never permits profile unlock or cleanup",
            "selected generation cannot complete before verification",
            "rollback cannot begin until both live resources are preserved",
        ):
            self.assertIn(case, source)

    def test_runtime_tests_cover_journal_round_trip_and_tampered_history_rejection(self):
        source = DART_TEST.read_text(encoding="utf-8")
        self.assertIn("CompensationTransactionJournal.decode(journal.encode())", source)
        self.assertIn("tampered journal operation history is rejected", source)
        self.assertIn("throwsFormatException", source)


if __name__ == "__main__":
    unittest.main()
