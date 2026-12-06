# Profile Database Key New-Device Installation

## Scope

Adds `ProfileDatabaseKeyInstallationService`, which installs one profile's
portable SQLCipher database-key envelope after that profile's metadata has
already been installed in the encrypted registry.

## Safeguards

- Requires a non-empty verified master password from the caller.
- Requires the target profile to exist exactly once in the installed registry.
- Uses the existing portable envelope authentication and local re-wrapping API.
- Reads the key back through the normal local unwrap operation before returning.
- Clears the transient database-key byte list after read-back verification.
- Existing destination database-key envelopes are never overwritten.

## Tests added

- Successful import and local key read-back.
- Unknown profile rejected before local key storage.
- Wrong password rejected without writing a local key envelope.
- Existing local database key preserved.

## Limitations

This milestone installs only the SQLCipher database key envelope. It does not
copy or restore the encrypted database file, receipt key, receipt files, or
commit a complete profile restore. The restore screen remains a read-only
verifier. The caller must verify the master password before invoking this
service.

Flutter/Dart tests and Android/iOS builds require the Flutter SDK and have not
been run in this environment.
