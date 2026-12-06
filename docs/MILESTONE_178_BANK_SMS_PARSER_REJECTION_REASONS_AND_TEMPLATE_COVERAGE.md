# Milestone 178: Bank SMS parser rejection reasons and conservative template coverage

## Delivered

- Added `BankSmsParseResult` and `BankSmsParser.parseDetailed()` while retaining the nullable `parse()` API for existing callers.
- Skipped messages now have stable, non-sensitive reason codes: empty message, over-limit message, non-transaction/unsettled notification, ambiguous direction, missing amount, and invalid amount.
- The bulk review screen shows a localized reason beside each skipped SMS. The original SMS remains visible only in the current review session; failure/import audit history continues to store aggregate metadata only.
- Extended generic transaction direction wording to include debit/debit transaction/withdrawal and credit/credit transaction/deposit forms.
- Added parser tests for these variants and rejection reasons, plus Gujarati and Hindi labels.

## Safety boundaries

- This is generic wording coverage, not a verified catalogue of every Indian bank or UPI provider template.
- The parser remains conservative. Ambiguous messages are skipped rather than guessed.
- No inbox permission, background SMS reading, automatic transaction creation, or transfer inference was added.
- Date/time remains a suggestion only when explicitly parsed; user review is still required.

## Verification

- Python tooling suite: **864 tests passed**.
- Flutter/Dart analyzer, Flutter tests, Android/iOS builds, and physical-device validation require SDK/toolchains not available in this environment and remain unverified.
