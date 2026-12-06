# Encrypted Backup Container Foundation

## Delivered

- Added a versioned binary container codec for a profile backup payload.
- AES-256-GCM authenticated encryption with a fresh 96-bit nonce.
- The header includes a format magic value, version, and profile ID.
- The full header is authenticated as GCM additional authenticated data.
- Import requires the expected profile ID, rejecting cross-profile restore.
- Wrong keys, tampered ciphertext, malformed headers, truncated input, and
  unsupported versions are rejected.
- Added unit tests for round-trip, wrong key, tampering, profile mismatch,
  unsupported version, truncation, and invalid key length.

## Key management boundary

This codec accepts a 32-byte key from its caller. It does not derive that key,
store it, or export it. Password-based backup KDF (planned Argon2id), offline
recovery-key integration, and key rotation remain separate tasks. Do not pass a
human password directly as `backupKey`.

## Important limitations

- This is a container encryption primitive, not the complete backup workflow.
- It encrypts one already-assembled byte payload in memory. It does not yet
  assemble SQLCipher DB, receipt files, receipt key envelope, registry
  envelope, or profile metadata into that payload.
- Large backups may require a streaming/chunked format to avoid high memory use.
- No Flutter SDK was available here, so tests, analyzer, and build were not run.
  The tests are source additions only; ZIP integrity is not runtime validation.
