# Selected-generation installation transaction protocol

This milestone converts the prior installation authorization into an immutable
transaction plan. It validates the same profile, marker, preservation-plan
digest, explicit generation choice, five-snapshot preservation journal, fresh
cryptographic candidate report, and exact database/receipt fingerprints.

The plan fixes the future operation order:
1. Install the selected receipt generation.
2. Install the selected database.
3. Reopen and cryptographically verify the selected generation.

Receipts are ordered before the database so the database is not switched to a
generation whose referenced receipts have not yet been installed. The plan
contains source paths and fingerprints, but intentionally does not resolve
canonical destination paths or perform staging/replacement. Those require a
separate native filesystem adapter and another review.

The transaction-plan digest binds profile, marker, preservation-plan digest,
choice, source database and receipt fingerprints, and operation order.

This is planning only. It does not append transaction journal records, stage
files, replace canonical artifacts, execute rollback, unlock the profile, or
delete recovery artifacts. Dart/Flutter tests, static analysis, Android/iOS
builds, and device crash/power-loss testing remain pending.
