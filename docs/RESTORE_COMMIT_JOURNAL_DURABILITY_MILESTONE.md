# Restore Commit Journal Durability Milestone

## Changes

- Moved the restore commit journal out of the disposable per-restore staging directory and into its parent app-private temporary recovery root.
- Moved the previous encrypted database rollback copy to the same recovery root so startup recovery can discover it after a process death.
- Scoped rollback database filenames by opaque profile ID to avoid collisions between different profiles.
- Updated crash-recovery inspection, recovery decision planning, and verified cleanup path checks to require the matching profile-scoped rollback filename.
- Refuse a new commit when a prior journal or rollback database artifact for that profile already exists. This preserves evidence for manual recovery instead of overwriting it.
- Added regression tests for top-level journal discovery and rejection of a rollback file belonging to a different profile.

## Safety boundary

This milestone improves crash artifact discoverability and path binding. It does not complete user-facing restore commit integration, prove power-loss durability on Android/iOS filesystems, or validate native SQLCipher behavior. The actual restore UI remains read-only until the remaining key-envelope and recovery decisions are integrated.

## Validation

Static source checks and ZIP integrity are performed for this package. Flutter/Dart tests and native builds require the Flutter/Dart SDK and Android/iOS toolchains.
