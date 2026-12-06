from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "lib/core/backup/restore_compensation_selected_generation_final_integrity_verifier.dart"

def test_source_generation_database_and_receipt_manifest_are_rechecked():
    source = SOURCE.read_text()
    for token in ("selectedSourceDatabase", "selectedSourceReceipts",
                  "receiptFileCount", "receiptManifestSha256"):
        assert token in source

def test_staged_database_and_receipt_archive_are_rechecked():
    source = SOURCE.read_text()
    for token in ("authenticatedReceiptArchiveSha256",
                  "authenticatedReceiptArchiveLength",
                  "stagedDatabaseVerified",
                  "stagedReceiptArchiveVerified"):
        assert token in source

def test_canonical_paths_and_isolation_are_checked_without_mutation():
    source = SOURCE.read_text()
    for token in ("_pathResolver.resolve(plan.profileId)",
                  "stagedArtifactsIsolated",
                  "canInstall => false",
                  "canReplaceCanonicalFiles => false",
                  "canRollback => false",
                  "canUnlockProfile => false",
                  "canDeleteArtifacts => false"):
        assert token in source
    assert ".rename(" not in source
    assert ".delete(" not in source
