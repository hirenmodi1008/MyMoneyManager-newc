# Milestone 173: Safer bank SMS review and reference-based duplicate guard

## What changed

- The bank SMS parser still accepts only one pasted message up to 5,000
  characters and requires a clear debit or credit signal.
- It rejects OTP/verification, balance-only, due-date, failed, declined,
  reversed, and pending-debit messages.
- It prefers an amount directly associated with the debit/credit action before
  falling back to a currency-marked amount. This reduces the chance of
  selecting a later balance figure in common message formats.
- It extracts a possible account suffix, sender, merchant/counterparty, and
  UTR/reference when present. These remain suggestions and are not treated as
  authoritative bank data.
- The review step passes the detected reference to the ordinary transaction
  entry form. The reference is editable and is stored in `reference_code` when
  the user explicitly saves the transaction.
- The transaction repository rejects a non-deleted transaction when the same
  normalized reference code already exists. The check is performed inside the
  transaction write path, so it also protects atomic batches and repeated SMS
  imports.
- No SMS inbox reading, background monitoring, SMS permissions, or automatic
  transaction creation were introduced.

## Safety and privacy boundaries

- Users must paste the SMS themselves.
- Parsing does not save the raw SMS or create a transaction.
- The detected account suffix is only a hint. The user still selects the
  actual app account in the transaction entry screen.
- Amount, kind, merchant, account suffix, and reference must be reviewed.
- Messages outside the conservative patterns are rejected for manual entry.
- Reference-based duplicate protection is not a complete duplicate detector:
  messages without a stable reference still need manual review, and a bank's
  reference format may vary by payment rail.

## Verification

- Python tooling suite: 844 tests passed.
- Existing test-suite ResourceWarnings about SQLite connections remain.
- Flutter/Dart formatting, analyzer, and widget tests were not run because the
  SDK is unavailable in this environment.
- Android/iOS builds and real-device SMS sample testing remain pending.
