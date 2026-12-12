from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class CrashRecoveryReconcilerSourceTests(unittest.TestCase):
    def test_reconciler_binds_journal_and_candidates_to_expected_identity(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("current.profileId != expectedProfileId", source)
        self.assertIn("current.markerPath != expectedMarkerPath", source)
        self.assertIn("current.markerDigest != expectedMarkerDigest", source)
        self.assertIn("candidate.markerDigest != expectedMarkerDigest", source)

    def test_inflight_operation_is_not_assumed_complete(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("latest.inFlightOperation != null", source)
        self.assertIn(
            "An operation was in flight at interruption; its side effects are uncertain.",
            source,
        )
        self.assertIn("manualReviewRequired", source)

    def test_reconciler_never_authorizes_mutation_unlock_or_cleanup(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("bool get canExecuteRecovery => false", source)
        self.assertIn("bool get canUnlockProfile => false", source)
        self.assertIn("bool get canDeleteArtifacts => false", source)
        self.assertNotIn("File(", source)
        self.assertNotIn("rename(", source)
        self.assertNotIn("delete(", source)

    def test_native_ambiguity_forces_manual_review(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("StagedPromotionRecoveryState.sourceOnly", source)
        self.assertIn("StagedPromotionRecoveryState.destinationOnly", source)
        self.assertIn("Staging filesystem state is ambiguous", source)


    def test_expected_identity_is_validated_before_reconciliation(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("expectedMarkerPath.trim().isEmpty", source)
        self.assertIn(r"^[0-9a-f]{64}$", source)
        self.assertIn("Expected marker identity is invalid.", source)

    def test_empty_journal_history_returns_blocked_read_only_report(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("if (journalSnapshots.isEmpty)", source)
        self.assertIn("CrashRecoveryReconciliationStatus.blocked", source)
        self.assertIn("No transaction journal snapshots are available.", source)

    def test_every_snapshot_is_bound_to_expected_profile_and_marker(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        for check in (
            "current.profileId != expectedProfileId",
            "current.markerPath != expectedMarkerPath",
            "current.markerDigest != expectedMarkerDigest",
            "A transaction snapshot is not bound to the expected profile and marker.",
        ):
            self.assertIn(check, source)

    def test_history_must_be_monotonic_prefix_extension(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn(
            "journalSnapshots[index - 1].isValidSuccessor(current)",
            source,
        )
        protocol = (
            ROOT / "lib/core/backup/restore_compensation_transaction_protocol.dart"
        ).read_text()
        self.assertIn("sameCompleted", protocol)
        self.assertIn("appendedCompleted", protocol)
        self.assertIn("next.completedOperations.last == inFlightOperation", protocol)
        self.assertIn("Transaction journal operation history is out of order.", protocol)

    def test_prior_inflight_operation_requires_completion_or_manual_preservation(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn(
            "journalSnapshots[index - 1].isValidSuccessor(current)",
            source,
        )
        protocol = (
            ROOT / "lib/core/backup/restore_compensation_transaction_protocol.dart"
        ).read_text()
        self.assertIn("inFlightOperation != null", protocol)
        self.assertIn("next.inFlightOperation == null", protocol)
        self.assertIn("next.completedOperations.last == inFlightOperation", protocol)
        self.assertIn(
            "Manual review preserves the exact in-flight state and operation history.",
            protocol,
        )
        runtime_tests = (
            ROOT / "test/core/backup/restore_compensation_crash_recovery_reconciler_test.dart"
        ).read_text()
        self.assertIn("in-flight operation forces manual review", runtime_tests)
        self.assertIn("skipped journal transition forces manual review", runtime_tests)

    def test_latest_manual_or_inflight_state_forces_review(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("latest.phase == CompensationTransactionPhase.manualRecoveryRequired", source)
        self.assertIn("latest.inFlightOperation != null", source)
        self.assertIn("An operation was in flight at interruption", source)

    def test_only_unambiguous_native_staging_states_can_qualify(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("StagedPromotionRecoveryState.sourceOnly", source)
        self.assertIn("StagedPromotionRecoveryState.destinationOnly", source)
        self.assertIn("Staging filesystem state is ambiguous, unsafe, or unavailable.", source)

    def test_candidate_reports_must_be_unique_and_identity_bound(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("!candidateKinds.add(candidate.kind)", source)
        self.assertIn("Cryptographic candidate reports are duplicated or bound to another identity.", source)
        self.assertIn("Both live and preserved-current generation reports are required.", source)

    def test_authenticated_choices_require_full_cryptographic_authentication(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("candidate.fullyAuthenticated", source)
        self.assertIn("candidate.profileId == expectedProfileId", source)
        self.assertIn("candidate.markerDigest == expectedMarkerDigest", source)

    def test_reconciliation_report_copies_lists_as_unmodifiable(self):
        source = (ROOT / "lib/core/backup/restore_compensation_crash_recovery_reconciler.dart").read_text()
        self.assertIn("List.unmodifiable(authenticatedChoices)", source)
        self.assertIn("List.unmodifiable(reasons)", source)

    def test_runtime_tests_cover_missing_journal_identity_and_staging_ambiguity(self):
        source = (ROOT / "test/core/backup/restore_compensation_crash_recovery_reconciler_test.dart").read_text()
        for case in (
            "matching journal and authenticated candidates remain review-only",
            "in-flight operation forces manual review even when candidates authenticate",
            "journal identity mismatch blocks reconciliation",
            "ambiguous native staging state forces manual review",
            "authentication reports from a different marker cannot qualify",
        ):
            self.assertIn(case, source)

    def test_runtime_tests_assert_all_recovery_capabilities_remain_disabled(self):
        source = (ROOT / "test/core/backup/restore_compensation_crash_recovery_reconciler_test.dart").read_text()
        self.assertIn("expect(report.canExecuteRecovery, isFalse)", source)
        self.assertIn("expect(report.canUnlockProfile, isFalse)", source)
        self.assertIn("expect(report.canDeleteArtifacts, isFalse)", source)


if __name__ == "__main__":
    unittest.main()
