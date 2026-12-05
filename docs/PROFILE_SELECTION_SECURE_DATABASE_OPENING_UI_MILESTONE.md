# Profile Selection & Secure Database Opening UI

## Added
- Replaced hard-coded preview profiles with the encrypted `ProfileRegistry`.
- Added `ProfileAccessScope` to share the same registry, database session controller,
  and master-password provisioner across the app.
- Added dynamic profile listing, create flow, and profile switching.
- Creating a profile provisions a unique random 256-bit SQLCipher key, wraps it in
  a profile-bound AES-GCM envelope, creates the database, and opens it.
- Selecting an existing profile asks for the master password, verifies it, unwraps
  that profile's key, and opens its SQLCipher database.
- Switching profiles closes the previous profile database session first.
- The session controller tracks the currently active profile and can adopt a newly
  provisioned database handle so app lock cleanup closes it too.

## Important boundaries
- This milestone opens an empty database only. Transaction, account, category,
  budget, ledger and reporting repositories are not implemented yet.
- The profile screen's create flow can leave a registry entry if database creation
  fails after registry insertion. The error is shown; no silent deletion is attempted.
- Biometrics still unlock the UI only. Opening a profile database requires the master
  password because biometric key wrapping is not implemented.
- Existing legacy profiles without a new encrypted key envelope cannot be opened
  through this flow until migration is completed and verified.
- No cross-profile data access is provided; switching closes the prior handle.

## Validation
- ZIP integrity checked.
- Flutter SDK unavailable in this environment, so analyzer, unit/widget tests and
  Android/iOS device builds have not been run.
