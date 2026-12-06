# Selected-generation installation safety gate

This milestone adds a fail-closed authorization gate for the next recovery
stage. It does not implement installation.

The gate requires:
- a valid immutable preservation plan;
- a preserved-recovery readiness report for the exact profile, transaction
  journal, plan digest, and completed five-snapshot preservation sequence;
- a selected generation whose kind matches the previously recorded explicit
  user choice;
- an exact profile-bound typed phrase:
  `INSTALL SELECTED GENERATION <profile-id>`;
- explicit acknowledgement of irreversible risk;
- confirmation that the profile database session is closed;
- fresh selected-generation reauthentication and exact equality of the
  selected database and receipt-tree fingerprints against the immutable plan.

The authorization receipt only permits preparation of a separately reviewed
installation protocol. It cannot install or replace canonical files, perform
automatic rollback, unlock the profile, or delete recovery artifacts.

No production UI integration or filesystem mutation is included. Dart/Flutter
tests, static analysis, Android/iOS builds, and real-device crash/power-loss
tests remain pending.
