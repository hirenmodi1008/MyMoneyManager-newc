# Preserved Generation Durable Authentication Audit

## Scope

Successful cryptographic authentication of a preserved current-generation
copy now writes a durable JSON Lines audit record.

## Record contents

- schema version and event type;
- opaque profile ID;
- recovery marker filename (not its absolute path);
- UTC authentication timestamp;
- SQLCipher integrity and foreign-key results;
- attachment and authenticated receipt counts;
- verified table row counts.

No password, database key, receipt key, receipt payload, or absolute preserved
artifact path is recorded.

## Persistence and coordination

- Records are appended to
  `private_restore_audit/profile_<profile-id>.jsonl` under the app documents
  directory.
- The existing per-profile maintenance lock serializes this writer with other
  cooperating maintenance operations.
- The append handle is exclusively locked and flushed before the UI reports
  successful verification.
- If audit persistence fails, the screen does not report the verification as
  successfully audited.

## Important limitations

This is a durable local audit trail, not a tamper-proof or cryptographically
signed log. A device owner, rooted device, privileged process, restore, or
filesystem rollback may alter or remove it. The current lock protects only
against writers that cooperate with the same lock. Portable Dart filesystem
APIs also cannot make the no-follow check and subsequent open atomic.

Only successful authentication events are recorded in this milestone.
Failed attempts and audit-log integrity chaining are not implemented.

## Tests added

Source-level tests cover record fields, secret exclusion, matching successful
reports, maintenance locking, and UI success ordering.

Flutter/Dart tests and Android/iOS builds have not been run in this environment.
