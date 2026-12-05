# Receipt Key Portability Milestone

## Delivered

- Added `exportPortableKeyEnvelope` and `importPortableKeyEnvelope` to
  `EncryptedAttachmentService`.
- The export contains only the profile's 32-byte receipt-encryption key, not
  receipt files or transaction data.
- The key is wrapped with AES-256-GCM using a password-derived key.
- PBKDF2-HMAC-SHA256 (310,000 iterations), HKDF-SHA256 key separation,
  a fresh 32-byte salt, a fresh 12-byte nonce, and profile-bound authenticated
  additional data are used.
- Envelope version, profile ID, KDF parameters, lengths, and authentication
  are checked during import.
- Import refuses to overwrite an existing receipt key.
- The caller is responsible for verifying the master password before invoking
  either operation. The envelope itself does not verify the master credential.

## Important limitations

- This is a receipt-key portability primitive only. It is **not** a backup or
  restore implementation.
- It does not include the SQLCipher database, profile registry, attachments,
  transaction metadata, or other profile keys.
- This version uses PBKDF2 because it matches the currently available
  credential-encryption approach in this project. It does not satisfy the
  planned Argon2id requirement for final password-protected backups.
- Exported envelopes are sensitive. Store them offline and never log or send
  them through untrusted channels.
- A successful source edit and ZIP integrity check do not establish Flutter
  compilation or runtime correctness. Flutter SDK validation was unavailable
  in this environment.

## Next required work

1. Integrate the receipt-key envelope with the offline recovery key lifecycle.
2. Implement authenticated SQLCipher database export/import.
3. Package database, encrypted receipts, profile metadata, and required keys in
   a versioned encrypted backup container.
4. Add restore staging, rollback protection, and post-restore integrity checks.
5. Add tests for wrong password, tampering, profile substitution, duplicate
   import, and successful receipt decryption after restore.
