# Profile Database Session Integration

## Added
- Added `ProfileDatabaseSessionController`.
- It verifies the master password, unwraps the selected profile's key envelope,
  opens the SQLCipher database, and tracks the active handle by opaque Profile ID.
- A transient mutable Dart key copy is zeroed after the SQLCipher open call returns.
- Added explicit close-one-profile and close-all operations.
- AppSessionManager now invokes an asynchronous cleanup callback on lock.
- The app root wires session locking to close all profile database handles.

## Important boundaries
- This does not add profile-selection UI or change the existing dashboard to open a
  profile database. The controller is the secure service entry point for that next step.
- Biometric unlock still confirms only the UI session. It cannot unwrap the
  master-password-derived profile key envelope. After biometric unlock, profile
  database opening still requires the master password until a separately designed
  hardware-backed biometric key-wrap flow exists.
- Clearing the transient Dart list does not prove native/plugin memory copies are
  erased. SQLCipher/native memory zeroization is not guaranteed.
- A lifecycle callback is best-effort; it cannot guarantee protection against
  process termination, compromised devices, or memory inspection.
- `closeAll()` errors are surfaced by the controller. The UI currently locks first
  and does not yet show a dedicated database-close failure recovery screen.

## Validation
- ZIP integrity checked.
- Flutter SDK was not available, so analyzer, tests, and device builds were not run.
