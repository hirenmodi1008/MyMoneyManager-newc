from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SCREEN = ROOT / "lib/features/profiles/presentation/profile_restore_recovery_screen.dart"
PREFLIGHT = ROOT / "lib/core/backup/restore_compensation_transaction_preflight.dart"


class LiveGenerationPreservationUiWiringContract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.screen = SCREEN.read_text()
        cls.preflight = PREFLIGHT.read_text()

    def test_phase_one_plan_is_built_from_verified_preflight(self):
        self.assertIn("RestoreCompensationPreservationPlanBuilder().build(", self.screen)
        self.assertIn("preflight: preflight", self.screen)

    def test_user_must_type_profile_bound_phrase_and_acknowledge_risk(self):
        self.assertIn("PRESERVE CURRENT DATA ${marker.profileId.value}", self.screen)
        self.assertIn("acknowledgeRisk", self.screen)
        self.assertIn("confirmationController.text ==", self.screen)

    def test_database_sessions_close_before_phase_two_gate(self):
        close = self.screen.index("await scope.databaseSession.closeAll();", self.screen.index("final preservationPlan"))
        gate = self.screen.index("RestoreCompensationTwoPhasePreservationGate()", close)
        self.assertLess(close, gate)
        self.assertIn("scope.databaseSession.openProfileIds.isNotEmpty", self.screen[close:gate])
        self.assertIn("scope.databaseSession.openProfileIds.isEmpty", self.screen[gate:])

    def test_phase_two_gate_revalidates_marker_and_both_candidates(self):
        gate = self.screen.index("preservationGate.authorize(")
        fresh_candidates = self.screen.index("final freshCandidates = await authenticate();", gate)
        executor = self.screen.index("RestoreCompensationLiveGenerationPreservationExecutor()", gate)
        preserve = self.screen.index(".preserve(", executor)
        self.assertLess(gate, fresh_candidates)
        self.assertLess(fresh_candidates, preserve)
        self.assertIn("readCurrentMarkerDigest: () => readDigest(marker.markerPath)", self.screen[gate:preserve])

    def test_native_journal_store_is_used_for_preservation(self):
        self.assertIn("NativeDurableCompensationTransactionJournalStore(", self.screen)
        self.assertIn("journalStore: journalStore", self.screen)

    def test_live_source_fingerprint_is_rechecked_by_read_only_reader(self):
        self.assertIn("fingerprintGeneration(", self.screen)
        self.assertIn("Future<CompensationArtifactFingerprint> fingerprintGeneration(", self.preflight)
        self.assertIn("_fingerprint(databasePath, receiptDirectoryPath)", self.preflight)

    def test_preservation_requires_exact_five_snapshot_completion_readback(self):
        self.assertIn("journalSnapshots.length != 5", self.screen)
        self.assertIn("CompensationTransactionPhase.liveReceiptsPreserved", self.screen)
        self.assertIn("journalSnapshots.last.completedOperations.length != 2", self.screen)

    def test_ui_reports_preserved_copy_without_enabling_install_or_unlock(self):
        self.assertIn("preservedLiveGeneration", self.screen)
        self.assertIn("Selected-generation installation, rollback execution, profile unlock and artifact cleanup remain disabled.", self.screen)
        self.assertNotIn("SelectedGenerationInstallationExecutor().", self.screen)

    def test_interrupted_native_journals_are_discovered_read_only(self):
        self.assertIn("_inspectCompensationTransactionJournals()", self.screen)
        self.assertIn("staging.list(followLinks: false)", self.screen)
        self.assertIn("NativeDurableCompensationTransactionJournalStore(", self.screen)
        self.assertIn("readSnapshots()", self.screen)
        self.assertIn("MANUAL REVIEW REQUIRED. This listing is not recovery approval.", self.screen)

    def test_native_journal_index_failure_does_not_hide_existing_recovery_items(self):
        scanner = self.screen.split(
            "_inspectCompensationTransactionJournals() async", 1
        )[1].split("Future<String?> _requestMasterPassword", 1)[0]
        self.assertIn("catch (_)", scanner)
        self.assertIn("ordinary restore", scanner)
        self.assertIn("recovery scanner", scanner)
        self.assertIn("return const [", scanner)

    def test_canonical_files_are_never_replaced_by_this_screen_path(self):
        review = self.screen.split("Future<void> _reviewCompensationGeneration", 1)[1].split(
            "Future<void> _recoverPreviousGeneration", 1
        )[0]
        self.assertNotIn("rename(", review)
        self.assertNotIn("delete(", review)
        self.assertNotIn("installSelectedDatabase", review)
        self.assertNotIn("installSelectedReceipts", review)


if __name__ == "__main__":
    unittest.main()
