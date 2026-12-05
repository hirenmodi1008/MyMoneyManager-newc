# Milestone 92: Rollback Authenticator Resource Bounds

The read-only rollback cryptographic authenticator now applies its own aggregate
resource limits, rather than relying only on the rollback-readiness caller.

- Rejects more than 10,000 attachment rows using the SQL count before loading
the attachment row list.
- Rejects more than 2 GiB of aggregate encrypted receipt payloads before reading
the payload that crosses the limit.
- Retains the existing per-receipt 15 MiB plaintext plus nonce/tag bound and
bounded file-handle read.

These checks limit work and memory exposure for direct authenticator callers,
including preserved-generation authentication. They do not provide an atomic
filesystem snapshot or eliminate path-based TOCTOU races.

Validation is reported separately in the milestone handoff. Flutter/Dart
runtime validation requires an installed Flutter/Dart SDK.
