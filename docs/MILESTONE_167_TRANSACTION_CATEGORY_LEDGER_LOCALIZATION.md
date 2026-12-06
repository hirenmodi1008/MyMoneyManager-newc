# Milestone 167: Transaction, Category, History and Ledger Localization

## Goal

Continue the phased English/Gujarati/Hindi localization rollout from Milestone 166
by covering the primary transaction lifecycle and the category and party-ledger
screens. Preserve finance data and user-authored content.

## Implemented

- Expanded the shared `AppStrings` Gujarati and Hindi catalogues for transaction
  entry, account/category selectors, date/time controls, transaction history,
  receipt actions, history filters, category management and ledger summaries.
- Localized the transaction creation form, including income/expense/transfer
  selection, amount, source/destination account, category, date/time controls,
  UTC timestamp copy feedback, note, save action and transfer explanation.
- Localized the transaction-history list title, search and advanced filters,
  account/category filters, date/amount bounds, paging actions, transaction
  detail labels and receipt-related actions.
- Localized category creation, subcategory creation, rename/archive dialogs,
  category type filters, empty state and category row actions.
- Localized primary party-ledger headings, search label, party summary labels,
  ledger entry filters, empty states and settlement actions/history summary.
- Preserved English fallback for catalogue keys not yet translated. Account,
  category, party and note values entered by users remain unchanged.
- Kept dates, timestamps, amounts, transaction types, profile data and database
  storage unchanged. This milestone changes presentation strings only.

## Scope boundary

This is a focused localization phase, not a claim that every finance feature is
fully translated. Transaction editing's remaining explanatory/validation text,
full settlement dialogs, reports, budgets, recurring transactions, notification
settings, import flows, security, backup/restore, and all error surfaces still
need a complete string inventory and translation review. Some long-form ledger
statement/export content also remains English.

## Verification

- Python tooling suite: **812 tests passed**.
- Added six source-contract tests for localized transaction entry, history,
  categories, ledger summaries, dynamic catalogue keys, and Gujarati/Hindi terms.
- Updated the existing transaction-edit source test to expect the localized
  account/category label calls.
- ZIP archive integrity checked after packaging.
- Flutter/Dart SDKs were not available in this environment. Dart formatting,
  Flutter analyzer, widget tests, and Android/iOS builds remain unverified.
