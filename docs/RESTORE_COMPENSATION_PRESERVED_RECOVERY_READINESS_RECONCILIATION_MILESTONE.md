# Preserved recovery readiness reconciliation

This milestone adds a read-only cross-check across four independent evidence
sets:

1. The immutable preservation plan created from the verified preflight.
2. The live-generation preservation executor's output receipt.
3. The cryptographic authentication report for the staged SQLCipher database
   and extracted receipt tree.
4. The complete durable journal history for the two preservation operations.

The reconciler requires the exact five-snapshot sequence:
- initial `prepared` snapshot,
- database-preservation write-ahead intent,
- database-preservation completion,
- receipt-preservation write-ahead intent,
- receipt-preservation completion.

It compares profile, marker, explicit generation choice, database hash/length,
receipt count/bytes/manifest hash, and staging path separation. Any mismatch
requires manual review.

A positive result means only that the preserved live-generation evidence is
consistent and cryptographically authenticated. It does not authorize selected
generation installation, rollback, profile unlock, or artifact deletion.
No filesystem mutation is performed by this reconciler.

Dart/Flutter tests, static analysis, Android/iOS builds, and device crash or
power-loss testing remain pending. The reconciler is not wired into the
production recovery screen.
