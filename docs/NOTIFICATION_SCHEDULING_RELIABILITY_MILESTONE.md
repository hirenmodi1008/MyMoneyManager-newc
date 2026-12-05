# Notification scheduling reliability milestone

## Delivered
- Notification runtime initialization is now retryable after a transient native plugin initialization failure.
- Concurrent callers reuse the same in-flight initialization future, avoiding duplicate initialization attempts.
- A failed initialization clears only the matching cached future and rethrows the original error. The next explicit operation can try initialization again.
- Existing reconciliation continues to schedule all desired notifications before pruning obsolete IDs. Deterministic notification IDs make repeated scheduling idempotent at the plugin request level.
- Existing profile switching, lock suspension, permission checks, and resume reconciliation remain in place.

## Important limits
- The local notifications plugin accepting a schedule request is not proof that Android/iOS delivered it.
- Android uses inexact scheduling; exact minute delivery is not guaranteed.
- Reboot restore, OEM battery policies, force-stop, permission revoke/regrant, timezone changes, and iOS delivery require real-device validation.
- The 30-day daily-summary window is replenished when the app reconciles again; long inactivity can allow the window to expire.

## Verification
- Added source-level regression checks for retry after initialization failure and sharing concurrent initialization.
- Python tooling tests do not replace Dart tests, Flutter analysis, APK builds, or physical-device tests.
