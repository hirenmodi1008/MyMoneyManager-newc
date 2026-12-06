# Milestone 181: Transaction entry and transfer currency guards

## Project direction

The project target remains a complete, functional Flutter Personal & Business Finance Manager for Android and iOS. Work in this milestone focuses on core transaction entry, not another Bank SMS-only feature.

## Implemented

### Full transaction entry
- The amount field now displays the currency code of the selected source account.
- The transaction record receives that account's currency code rather than relying on the record model's INR default.
- The transfer destination selector only offers accounts using the same currency as the selected source.
- Changing the source account re-evaluates the destination and clears/reselects it when it is no longer eligible.
- The save action performs a UI-level same-currency check before submitting a transfer.
- The in-form Add Account dialog defaults to the currently selected source account currency, allowing a matching destination account to be created without silently defaulting to INR.

### Quick Entry
- The amount prefix follows the selected account currency.
- Transfer destination choices are restricted to accounts in the source account currency.
- Changing the source account recalculates eligible destination choices.
- The existing save-time currency check remains in place.

### Repository-level financial guard
- `TransactionRepository._insertValidated` already enforced source-account/transaction currency equality and same-currency transfer requirements. Those repository checks remain the final authority, protecting imports and any future UI callers as well as the two entry screens.
- No foreign-exchange conversion is attempted. A cross-currency transfer is rejected rather than silently treating unlike minor-unit amounts as equal.

### Data safety
- No schema migration or historical transaction rewrite was required.
- Existing transaction timestamps, account balances, and transaction records are not mutated by this milestone.
- Amount input continues to follow the current two-decimal minor-unit model. Currency-specific decimal scales are not implemented yet.

## Verification

- Python tooling suite: 876 tests passed.
- Added source-contract tests for full transaction entry, Quick Entry, repository source/destination currency guards, and Gujarati/Hindi transfer messages.
- Flutter and Dart SDK were unavailable. Dart formatting, analyzer, Flutter unit/widget tests, Android/iOS builds, and real-device tests were not run.
