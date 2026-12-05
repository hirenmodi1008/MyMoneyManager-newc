# App Lifecycle & Database Session Hardening Milestone

## Changes

### 1. Concurrent profile-open protection

- Concurrent requests to open the same profile share one in-flight future.
- A concurrent request to open a different profile is rejected instead of racing to occupy the single active-profile slot.
- A direct `openProfile` call is rejected if another profile is already active. Callers must use `switchProfile`.
- Adopting a provisioned profile handle is also rejected while a different profile is active. The profile-creation UI closes the current database session before provisioning and adopting the new profile.
- `switchProfile` waits for a different in-flight open to settle, closes the old session, and then opens the requested profile.
- Closing a profile while its open is pending triggers session cleanup so the pending open is invalidated by the lifecycle generation.

### 2. Regression tests added

- Duplicate same-profile open requests share one future and one native open.
- Competing profile open is rejected while another profile is opening.
- Direct open cannot leave two profiles active.
- Profile switching closes the previous handle before opening the next.
- Closing a profile during native open prevents the late handle from being adopted.
- Background lifecycle pause locks the app; unlock waits until asynchronous database cleanup finishes.

## Security behavior

- Lock/close increments the lifecycle generation. Credential verification, envelope unwrapping, or native open work started before that boundary cannot be adopted afterward.
- The SQLCipher factory still owns native in-flight open/mutation coordination and closes registered handles during `closeAll`.
- This milestone does not claim that an operating-system force-stop can await Dart cleanup. Abrupt process termination remains a platform-level limitation.

## Validation status

The ZIP is integrity-checked and source integration checks are performed. Flutter/Dart SDK is unavailable in this environment, so tests, analyzer, and formatter have not been run. Physical Android/iOS lifecycle and SQLCipher tests remain required.
