# Milestone 194: Account transfer balance and history integration

## Project goal

The product remains a complete offline-first Flutter Personal and Business
Finance Manager for Android and iOS. This milestone improves correctness and
clarity across the existing account, transaction and dashboard workflows.

## Changes

### Account history

- Each transfer is classified from the selected account's perspective.
- The destination account sees **Transfer in** and a positive amount.
- The source account sees **Transfer out** and a negative amount.
- The other account is displayed as the transfer counterparty.
- Ordinary income and expense signs remain unchanged.
- History dates now use the user's configured display date format instead of
  a hard-coded day/month/year rendering.

### Dashboard recent activity

- Recent transfer rows now show both source and destination account names.
- Transfer remains a single transaction record and does not become income or
  expense in cash-flow totals.
- Existing account balance arithmetic remains opening balance + income -
  expense + transfer in - transfer out.
- Currency groups remain separate. No exchange-rate conversion or mixed-currency
  grand total is introduced.

### Localization and regression coverage

- Added Gujarati and Hindi translations for transfer direction and
  From/To counterparty labels.
- Added Dart regression tests for account history direction, signs, date
  preference, localization and dashboard source/destination context.
- Added Python source-contract checks for the same integration points.

## Verification

- Python source-contract suite: 936 tests passed.
- ZIP archive integrity checked after packaging.
- Flutter/Dart SDK is still not installed in this workspace. Dart formatting,
  analyzer, Flutter tests and Android/iOS builds remain unverified.
- The Dart regression tests are present but have not been executed here.

## Financial safety

No transaction, account balance, ledger settlement, opening balance or database
row is modified by these presentation changes. Transfer remains a single
transaction with source and destination account references. No currency
conversion is performed. No automatic financial repair or posting is added.
