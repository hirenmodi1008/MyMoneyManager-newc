# Milestone 87: Fresh Reauthentication Fail-Closed Handling

## Production change
- The fresh reauthentication gate rejects a current journal digest unless it is exactly 64 lowercase hexadecimal characters.
- A journal digest read exception returns a blocked, review-only authorization result and prevents candidate authentication from running.
- A fresh candidate authentication exception also returns a blocked result with no selected generation.
- The gate remains review-only. It cannot mutate files or unlock a profile.

## Tests added
- Malformed current journal digest is rejected before candidate authentication.
- Journal digest reader exception fails closed.
- Fresh candidate authentication exception fails closed.

## Validation limits
Dart/Flutter tests and builds require the Flutter SDK and were not run in this environment. Python source-contract tests and the native C++ host harness do not replace Dart tests, Android/iOS builds, or device testing.
