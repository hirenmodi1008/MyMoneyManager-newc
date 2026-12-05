# Master Password Rotation: Secure Storage Scalability Milestone

## Scope

The rotation journal previously used one secure-storage value for the entire
serialized journal. The journal grows with the number of profiles because it
contains both the old and new encrypted key envelopes for every profile.

This milestone changes the Flutter secure-storage adapter to store the journal
payload in bounded-size chunks and publish a small manifest only after every
chunk has been written.

## Implementation

- Journal payload is split into 2,000-character chunks.
- Each chunk is stored under a transaction-specific key.
- A version-2 manifest records the transaction identifier and chunk count.
- The manifest is written last and acts as the publication marker. A reader
  will not return a partial payload when a chunk is missing or malformed.
- The adapter rejects more than 10,000 chunks (a serialized payload larger than
  approximately 20 million characters).
- `read()` reconstructs the original encoded journal for the existing rotation
  service. The rotation service contract is unchanged.
- The adapter continues to read the legacy version-1 single-value journal so a
  pending rotation created by an older app version can still be recovered.
- `delete()` removes the manifest, legacy record, and all version-2 chunk keys.
- A new write is refused while a journal already exists. This prevents an
  accidental second write from overwriting recovery data.

## Security and failure behavior

The journal still contains only encrypted database-key envelopes and master
credential verifier records. It does not contain plaintext master passwords or
plaintext SQLCipher keys.

Chunks are written before the manifest. If a write is interrupted before the
manifest is published, `read()` returns no version-2 journal; abandoned chunks
are cleaned up before the next write or during deletion. If the manifest exists
but a chunk is missing, `read()` throws a format exception rather than returning
truncated data. The caller must treat that as a recovery failure and keep profile
unlock blocked.

This design reduces per-item value size but does not make a multi-keychain write
transaction atomic. The manifest is the commit marker for journal publication.

## Validation status

- Source-level review performed for chunk bounds, manifest validation, legacy
  journal fallback, and incomplete-chunk rejection.
- ZIP packaging and archive integrity checked for this milestone.
- Flutter tests, Dart analyzer, Android build, iOS build, and physical-device
  Keychain/Keystore checks were not run because Flutter/Dart SDKs and devices
  were not available in the execution environment.

## Remaining production checks

1. Verify the actual platform storage behavior and per-item limits on supported
   Android and iOS versions.
2. Inject failures during each chunk write, manifest write, and deletion.
3. Confirm `readAll()` permissions and behavior on both platform adapters.
4. Test migration from a real version-1 pending journal on devices.
5. Consider authenticated integrity metadata for the chunk manifest if the
   threat model requires detection of malicious secure-storage modification.
