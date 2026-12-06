# Milestone 176: Bank SMS manual correction before import

## Delivered

- Every non-duplicate detected SMS review row now exposes editable amount, transaction type (income/expense), merchant/counterparty, and bank reference fields.
- The selected transaction is created from the corrected review-row values, not the original parser candidate values. The original SMS remains visible as source evidence and is not modified.
- Amount input is checked for a positive, finite value within the supported integer-minor-unit range. Invalid or empty values block the entire selected batch before database writes.
- Changing income/expense type clears the previously selected category so an expense category cannot accidentally remain attached to an income row (or vice versa).
- Selected rows are checked for duplicate non-empty references after manual edits. The repository's existing database-side duplicate-reference guard remains the final protection against references already stored in transaction history.
- New correction field labels are localized in Gujarati and Hindi.
- Added source-contract tests for corrected-field persistence, validation, and localization.

## Safety and limitations

- The parser remains conservative and does not infer transfers. The user can correct only between income and expense in this review flow.
- This is still manual paste-and-review. No inbox/SMS permission or automatic message reading was introduced.
- Parser suggestions are not proof that the detected transaction is genuine. The user must compare the corrected values with the original SMS and bank statement.
- The amount field uses a decimal input and rounds to the nearest minor currency unit. The current app's transaction amount model stores integer minor units.
- Flutter/Dart SDK is unavailable in the build environment, so Dart formatting, analyzer, Flutter tests, Android/iOS builds, and device UI testing were not run. Python tooling tests do not replace those checks.

## Verification

- Python tooling suite: 858 tests passed.
