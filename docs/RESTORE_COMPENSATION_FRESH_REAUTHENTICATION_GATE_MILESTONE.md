# Restore Compensation Fresh Reauthentication Gate

This milestone adds a SHA-256 fingerprint for the compensation intent journal
and a fresh-authentication gate for a user's previously reviewed generation
choice.

## Behaviour

- Each candidate authentication report carries the SHA-256 digest of the exact
  compensation journal bytes read during that authentication pass.
- The comparison planner rejects candidate reports that do not share the same
  journal digest or expected profile identity.
- Before fresh database/receipt authentication, the gate rereads the current
  journal digest and blocks immediately if it differs from the reviewed digest.
- It then invokes the injected candidate authenticator again and verifies the
  same profile, marker path, marker digest, and explicit selected generation.
- A selected generation that no longer authenticates is blocked.
- The result is explicitly `authorizedForReviewOnly`. It is not permission to
  mutate files or unlock a profile.

## Important boundary

This milestone does **not** execute recovery. A safe transactional executor
still needs separately reviewed no-follow filesystem operations, durable
write-ahead progress, atomic same-volume replacement where supported, recovery
after process death, and a rollback/verification protocol. Until that exists,
all artifacts must remain untouched and the profile must remain locked.

## Validation

Python source-contract tests are provided. Dart runtime tests are included but
require Flutter/Dart SDK execution. `flutter analyze`, Android/iOS builds, and
device tests remain pending.
