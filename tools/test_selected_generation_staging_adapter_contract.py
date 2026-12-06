from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "lib/core/backup/restore_compensation_selected_generation_staging_adapter.dart"

def test_native_staging_is_durable_and_private():
    source = SOURCE.read_text()
    assert "nativeBridgeAvailable" in source
    assert "durableFileSync" in source
    assert "durableDirectorySync" in source
    assert "getRestoreStagingDirectory" in (ROOT / "lib/core/backup/restore_compensation_native_capabilities.dart").read_text()

def test_both_artifacts_are_hash_and_length_checked():
    source = SOURCE.read_text()
    for token in (
        "plan.sourceFingerprint.databaseSha256",
        "plan.sourceFingerprint.databaseLength",
        "receiptArchiveSha256",
        "receiptArchiveLength",
        "VerifiedFileStagingAdapter",
        "syncStagedFile",
    ):
        assert token in source

def test_canonical_installation_is_not_enabled():
    source = SOURCE.read_text()
    for token in (
        "canPromoteToCanonicalProfilePaths => false",
        "canReplaceCanonicalFiles => false",
        "canRollback => false",
        "canUnlockProfile => false",
        "canDeleteStagedArtifacts => false",
    ):
        assert token in source
    assert "promoteStagedFileNoReplace(" not in source
