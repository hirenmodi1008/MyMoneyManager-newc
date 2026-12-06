# Restore compensation two-phase preservation plan

This milestone adds a strict, non-mutating two-phase authorization boundary.

## Phase one: immutable preservation plan

A verified transaction preflight is frozen into a profile-bound plan. Its SHA-256
covers the profile, marker path and digest, transaction filename, explicit
generation choice, and both live/preserved database and receipt fingerprints.

## Phase two: fresh authorization

The gate requires the exact phrase `PRESERVE CURRENT DATA <profileId>`, explicit
irreversible-risk acknowledgement, confirmation that the database session is
closed, an unchanged marker digest, and a fresh preflight whose paths and
fingerprints exactly match phase one.

The returned receipt authorizes a separately implemented preservation step
only. It does not copy or replace files, install the selected generation,
unlock the profile, or delete recovery artifacts.

## Important limitation

The screen does not yet provide a trusted database-session-closed callback or
invoke this gate. This milestone establishes and tests the core contract only.
No production preservation executor is enabled. Dart/Flutter tests and Android
and iOS builds remain pending where the SDK/toolchains are unavailable.
