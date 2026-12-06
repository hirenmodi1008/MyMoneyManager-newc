# Receipt Recovery-Key Integration Milestone

## Delivered

- Added recovery-key protected export/import methods to
  `EncryptedAttachmentService`.
- The methods accept the existing 256-bit offline recovery key format
  (43-character unpadded Base64URL encoding).
- Receipt key is wrapped with AES-256-GCM, a fresh 12-byte nonce, and
  profile-bound authenticated additional data.
- Import checks envelope version, protection type, profile ID, field lengths,
  and GCM authentication.
- Import refuses to overwrite an existing receipt key.
- The recovery key and decrypted receipt key byte arrays are cleared after
  use on a best-effort basis.

## Scope and limitations

- This connects receipt-key portability to the existing offline recovery-key
  secret, but it does not change the registry recovery envelope or recovery UI.
- The caller must first verify the offline recovery key through the existing
  recovery workflow, then pass the same key to these methods.
- This still does not create a complete backup. The SQLCipher database,
  encrypted receipt files, profile registry, and other profile-specific
  metadata must still be packaged and restored together.
- No Flutter SDK was available, so analyzer, build, and runtime tests were not
  run. ZIP integrity is checked separately and is not a substitute for them.
