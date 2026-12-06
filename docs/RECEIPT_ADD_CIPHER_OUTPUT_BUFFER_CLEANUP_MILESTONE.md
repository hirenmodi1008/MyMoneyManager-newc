# Receipt Add Cipher Output Buffer Cleanup

## Changes
- `EncryptedAttachmentService.add()` now retains references to the temporary ciphertext and authentication-tag buffers returned by AES-GCM.
- Those buffers are copied into the persisted receipt payload and then cleared in the encryption `finally` block.
- The same cleanup scope also clears the source plaintext and nonce, including when encryption or payload assembly fails.
- Receipt payload format, AES-GCM parameters, storage layout, and the 15 MiB source limit are unchanged.

## Validation
- Python source-contract tooling tests cover the buffer ownership and cleanup ordering.
- Dart source-contract tests are included but have not been executed because Flutter/Dart SDK is unavailable in this environment.
- This does not prove runtime zeroization inside the cryptography package or Dart runtime.
- Flutter analysis, Dart tests, Android/iOS builds, and device testing remain outstanding.
