# Milestone 53: Controlled Flutter Bridge for Android Documents Parity

## Added

- A single MethodChannel operation: `inspectAndroidDocumentsDirectoryParity`.
- The channel accepts only `documentsCandidatePath`; it does not accept a trusted root, profile path, staging path, component list, or mutation request.
- Android `MainActivity` chooses the trusted comparison directory from `filesDir`, verifies candidate canonical-path equality, checks the final entry type, and invokes the private JNI identity comparator. Native library/linkage failures are converted to a controlled operation failure rather than escaping as an uncaught linkage error.
- The native result is converted to a typed map with status, errno, both directory identities, and explicit comparison flags.
- A Dart client validates absolute-path input and parses the result strictly. Missing, malformed, failed, or unavailable results return an unavailable report. A verified result requires exact device and inode identity.
- Flutter unit tests cover relative-path rejection, successful same-object result parsing, identity mismatch, and fail-closed handling of incomplete/native failure results.

## Security boundaries

- The bridge is read-only.
- The caller cannot choose the trusted root.
- The caller cannot request arbitrary path traversal.
- The operation is not a restore capability and does not authorize any directory operation.
- No receipts directory transaction, rename, journal append, retry, cleanup, or deletion is enabled.
- The Android `filesDir` mapping is not assumed: a mismatch is rejected by Kotlin.
- The native final-component `O_NOFOLLOW` and Kotlin canonical/lstat checks do not claim complete race immunity for every ancestor component.

## Verification status

Source checks and host C++ tests are available from prior milestones. The new Flutter unit tests were authored but not executed because Flutter/Dart SDKs are unavailable. Android Kotlin/CMake/NDK compilation, JNI load, emulator execution, and physical-device execution were not run. Therefore this bridge is implemented in source but not runtime-verified.
