from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/ledger_repository.dart"
SCREEN = ROOT / "lib/features/finance/presentation/ledger_screen.dart"
SETUP = ROOT / "scripts/setup_flutter.sh"
VERIFY = ROOT / "scripts/verify_flutter.sh"
WORKFLOW = ROOT / ".github/workflows/flutter-ci.yml"


class LedgerReconciliationAndFlutterSetupTests(unittest.TestCase):
    def test_reconciliation_audit_checks_transaction_link_integrity(self):
        source = REPOSITORY.read_text()
        start = source.index("Future<List<Map<String, Object?>>> reconciliationFindings")
        end = source.index("Future<List<Map<String, Object?>>> settlements", start)
        method = source[start:end]
        for token in (
            "missing_linked_transaction",
            "linked_transaction_deleted",
            "linked_transaction_mismatch",
            "ledger:$settlementId",
            "missing_or_invalid_reversal_transaction",
            "duplicate_reversal_transactions",
            "entry_settled_total_mismatch",
            "active_settlement_total",
        ):
            self.assertIn(token, method)
        self.assertNotIn("database.update(", method)
        self.assertNotIn("database.insert(", method)
        self.assertNotIn("database.delete(", method)

    def test_audit_screen_is_explicitly_read_only(self):
        source = SCREEN.read_text()
        self.assertIn("reconciliationFindings()", source)
        self.assertIn("Ledger reconciliation audit", source)
        self.assertIn("This audit is read-only. No financial records were changed.", source)
        self.assertIn("_showReconciliationAudit", source)

    def test_flutter_version_is_pinned_and_setup_is_reproducible(self):
        self.assertEqual((ROOT / ".flutter-version").read_text().strip(), "3.38.5")
        setup = SETUP.read_text()
        self.assertIn('git clone --depth 1 --branch "$FLUTTER_VERSION"', setup)
        self.assertIn("flutter doctor -v", setup)
        self.assertIn("dart --version", setup)

    def test_verification_script_and_ci_run_required_checks(self):
        verify = VERIFY.read_text()
        workflow = WORKFLOW.read_text()
        for token in (
            "dart format",
            "flutter analyze --fatal-infos",
            "flutter test --reporter expanded",
            "flutter build apk --debug",
            "flutter build ios --simulator --no-codesign",
        ):
            self.assertIn(token, verify)
        self.assertIn("./scripts/verify_flutter.sh --android", workflow)
        self.assertIn("./scripts/verify_flutter.sh --ios", workflow)
        self.assertIn("flutter-version-file: .flutter-version", workflow)


if __name__ == "__main__":
    unittest.main()
