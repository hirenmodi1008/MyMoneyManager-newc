# Recovery Export Key Acquisition Cleanup Milestone

## Change

`EncryptedAttachmentService.exportRecoveryKeyProtectedEnvelope()` now enters its
`try/finally` cleanup scope immediately after decoding the recovery key. The
installed receipt key is extracted inside that scope and held in a nullable
local until acquisition succeeds.

## Why

Previously, receipt-key extraction happened before the `try` block. If secure
storage access, `_getKey()`, or `extractBytes()` failed, the already-decoded
recovery-key byte buffer could bypass the method's cleanup. Moving acquisition
inside the protected scope ensures the recovery-key buffer is cleared on those
failure paths as well.

## Preserved behavior

- Recovery envelope JSON and encoding are unchanged.
- AES-GCM, AAD, nonce size, and key sizes are unchanged.
- The existing recovery-key validation remains unchanged.
- The receipt key buffer is cleared when acquired, and the recovery key buffer
  is cleared on both success and failure.

## Validation

A Python source-contract test and a Dart source-contract test were added. The
Python tooling suite is run for this milestone. Dart tests, Flutter analysis,
platform builds, and device-level failure injection require a Flutter/Dart SDK
and platform toolchains not available in this environment.
