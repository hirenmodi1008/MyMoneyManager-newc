# Cross-Device Local Database Key Installation Milestone

## Scope

This milestone adds a safe import path for the portable database-key envelope.
It does not yet provision a complete profile or commit a restored database.

## Implementation

- `ProfileKeyEnvelopeService.importPortableDatabaseKeyEnvelope` authenticates
  and decrypts the portable envelope using the destination's verified master
  password.
- The recovered 32-byte SQLCipher key is re-wrapped using the destination
  installation's local master-credential salt and the existing local envelope
  format.
- Existing local envelopes are rejected, never overwritten.
- The transient database-key byte list is cleared in a `finally` block.
- The normal `unwrapDatabaseKey` path can open the newly installed local
  envelope.

## Regression tests added

- Portable envelope imported on a second installation and local unwrap returns
  the original key.
- Existing local envelope remains unchanged when import is attempted.
- Wrong password does not create a local envelope.

## Explicit limitations

This is a key-envelope installation primitive only. It does not create the
profile registry entry, import the portable receipt key, install the encrypted
database, restore the registry recovery envelope, or run the complete
transactional restore. Those operations must be coordinated with rollback
protection before this can be described as full cross-device restore.

## Verification status

The Dart tests are added but have not been executed in this environment unless
a Flutter/Dart SDK is available. Source-level checks and ZIP integrity are
reported separately in the delivery note.
