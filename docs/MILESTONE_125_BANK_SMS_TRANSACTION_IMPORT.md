# Milestone 125: Bank SMS Transaction Import

## Delivered

- Added a conservative on-device parser for one user-pasted bank SMS.
- Detects explicit debit or credit language and an INR amount.
- Rejects ambiguous debit/credit messages, OTP/verification texts, balance-only texts, failed/declined/reversed messages, and oversized input.
- Extracts a possible merchant and transaction reference when recognizable.
- Adds a Settings entry for SMS import.
- Shows detected information before opening the existing transaction entry screen.
- Prefills amount, income/expense type, and an editable note. The user must still choose the account and category, review the values, and explicitly save through the existing repository validation.
- Does not persist the pasted SMS or create a transaction automatically.

## Privacy and platform limitation

This milestone deliberately does not request `READ_SMS` or `RECEIVE_SMS`, and does not read the inbox or listen to incoming SMS. Android SMS permissions are restricted and can create Google Play distribution/policy issues. A user-paste flow avoids broad inbox access and keeps the source message out of stored import history.

This is not automatic incoming SMS detection. The parser supports common explicit INR debit/credit phrasing but cannot guarantee compatibility with every bank, card issuer, language, or message template. Ambiguous messages are rejected rather than guessed.

## Validation

Source-contract tests cover the parser guardrails, no-SMS-permission design, review-before-save flow, and integration with the existing transaction form. Flutter/Dart formatting, analyzer, Flutter tests, platform builds, and device testing require a Flutter SDK and were not available in this environment.
