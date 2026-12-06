# Profile Receipt Key New-Device Installation

## Scope

Adds `ProfileReceiptKeyInstallationService` to install a profile's portable
receipt-encryption key on a new device.

## Preconditions

1. The target profile exists exactly once in the installed profile registry.
2. The profile's local SQLCipher database-key envelope is already installed.
3. The caller has verified the master password and supplies the portable
   receipt-key envelope.

## Installation behavior

- Rejects blank passwords and envelopes.
- Rejects unknown or duplicate registry profile IDs.
- Requires the profile's database-key envelope to exist before receipt-key
  installation.
- Uses the existing authenticated portable receipt-key import routine.
- Refuses to overwrite an existing receipt key.
- Reads the stored value back and validates that it decodes to exactly 32 bytes.

## Tests added

- Successful installation and read-back validation.
- Unknown registry profile rejected.
- Missing database-key envelope rejected.
- Incorrect master password rejected without writing a key.
- Existing receipt key preserved without overwrite.

## Important limitations

This milestone installs only the receipt encryption key in secure storage.
It does not restore the SQLCipher database, encrypted receipt files, or
transaction attachment records. It does not commit a complete backup restore.

Flutter/Dart tests and platform builds must be run in an environment with the
Flutter SDK. Static checks and archive integrity checks are not substitutes
for those tests.
