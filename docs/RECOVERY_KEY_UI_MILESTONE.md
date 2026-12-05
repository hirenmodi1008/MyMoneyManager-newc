# Offline Recovery Key UI Milestone

## Added
- A dedicated Offline Recovery Key screen.
- One-time display of a newly generated 43-character recovery secret.
- Selectable key text without automatic clipboard copying.
- Explicit checkbox and acknowledgement before dismissing the displayed secret.
- Recovery-key input with hidden-by-default text.
- Recovery action with generic failure messaging.
- Navigation entry from the Profiles screen.

## Important limitations
- The UI does not yet persist an acknowledgement receipt. It requires confirmation in the current setup flow only.
- The recovery envelope remains on the current device's app-support storage. Cross-device recovery requires future encrypted-backup integration of this envelope.
- The key is shown once in widget memory; leaving the screen clears the in-memory value. A lost key cannot be displayed again.
- Secure-storage biometric access-control flags are not yet configured or verified.
- The Profile screen still contains preview profile tiles; profile CRUD is not connected.
- No Flutter/Dart compilation, widget tests, or device tests were run in this environment. This is source-only, not production-ready.
