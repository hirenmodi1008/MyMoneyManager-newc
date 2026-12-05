# Preserved Generation Audit Log Integrity

## Changes

- New audit records use SHA-256 hash chaining.
- Each record stores `previous_record_hash` and `record_hash`.
- The hash covers the canonical JSON encoding of the record without its own
  `record_hash` field.
- The first chained record anchors the exact bytes of any legacy JSONL prefix.
- The appender verifies the existing log before appending and verifies the
  complete log again after flushing the new record.
- The recovery screen adds a read-only `Verify audit log integrity` action and
  displays legacy-prefix and hash-linked record counts.

## Legacy records

Records written before this milestone do not have per-record hashes. They are
not claimed to be historically authenticated. Their exact byte sequence is
anchored by the first chained record, so later edits to that prefix are
detectable after the chain exists. If no chained record has yet been written,
legacy-only logs have no cryptographic integrity guarantee.

## Security limits

SHA-256 chaining detects accidental corruption and modifications that do not
also rewrite all later hashes. It is not a digital signature or a secret-key
MAC. An attacker who can rewrite the entire local file can recompute the chain.
The audit log remains local and is not tamper-proof. The file lock only
coordinates cooperating writers.

## Tests added

Source tests cover previous-hash linkage, record hash verification, legacy
prefix treatment, pre/post append verification, and screen visibility.

Flutter/Dart tests and Android/iOS builds have not been run in this environment.
