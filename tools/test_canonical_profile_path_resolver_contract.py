from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "lib/core/backup/restore_compensation_canonical_profile_path_resolver.dart"

def test_uses_real_application_storage_apis():
    source = SOURCE.read_text()
    assert "databaseFilePathForRecovery(profileId)" in source
    assert "cipher.getDatabasesPath" in source
    assert "getApplicationDocumentsDirectory" in source
    assert "'private_receipts'" in source

def test_enforces_profile_bound_canonical_paths():
    source = SOURCE.read_text()
    assert "canonical UUIDv4" in source
    assert "p_${profileId.value}.db" in source
    assert "databasePath != expectedDatabasePath" in source
    assert "receiptDirectory =\n        p.join(privateReceipts, profileId.value)" in source

def test_read_only_and_no_follow_links():
    source = SOURCE.read_text()
    assert "followLinks: false" in source
    assert "FileSystemEntityType.directory" in source
    assert "FileSystemEntityType.file" in source
    for forbidden in (".create(", ".delete(", ".rename("):
        assert forbidden not in source
