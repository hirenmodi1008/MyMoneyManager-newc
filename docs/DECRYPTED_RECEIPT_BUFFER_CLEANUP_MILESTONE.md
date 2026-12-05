# Decrypted Receipt Buffer Cleanup

## Change

`EncryptedAttachmentService.read()` now copies decrypted receipt bytes into the
`Uint8List` returned to the caller, then clears the original plaintext buffer
in a `finally` block. The cleanup therefore also runs if creating the returned
copy throws.

## Compatibility

The method signature, authenticated decryption inputs, receipt format, and
caller-visible returned bytes are unchanged. The caller remains responsible
for disposing of the returned plaintext bytes when no longer needed.

## Validation

Python tooling tests and source-contract checks cover the copy-before-clear
ordering and `finally` cleanup. These checks inspect source structure only.
Flutter/Dart tests, runtime decryption tests, builds, and device QA were not
run because the Flutter SDK and target toolchains are unavailable in this
environment.

## Limitation

Explicitly clearing this Dart list does not guarantee zeroization of copies
managed internally by the cryptography package or Dart runtime.
