# Milestone 166: App Language Foundation and Core Screen Localization

## Goal

Introduce a persistent, device-level language preference for English, Gujarati,
and Hindi, and begin a controlled localization rollout on the primary dashboard,
settings, and account-management screens.

## Implemented

- Added `AppLanguagePreferences`, backed by the existing secure-storage package.
  The preference is device-level and is not stored in or coupled to a finance
  profile. Only `en`, `gu`, and `hi` are accepted.
- Added a locale notifier so a language change updates the running app without
  requiring an app restart.
- Registered Flutter Material, Widgets, and Cupertino localization delegates
  and all three supported locales at the `MaterialApp.router` root.
- Added a small translation catalogue with English fallback behavior for strings
  not yet translated.
- Added a Settings language selector and persisted selection.
- Localized primary dashboard labels and navigation chips, and account screen
  labels, dialogs, archive state, and empty states in Gujarati and Hindi.
- Dashboard month names now use the selected locale. Stored transaction dates
  and finance values are unchanged.
- Kept existing customizable date-format preference independent from language.

## Explicit scope boundary

This is the first localization rollout, not a claim that every screen is fully
translated. Transaction entry/history, categories, ledger, reports, budgets,
notifications, backup/restore, security and error messages still need a full
string audit and translation pass. User-created account/category/party names,
notes, imported data, and bank descriptions are intentionally not translated.

## Data and compatibility safety

- No finance schema or transaction data changes.
- Language preference is stored separately from the encrypted profile database.
- Unknown translation keys fall back to the English source string.
- Changing language does not alter currency, amounts, dates stored in the DB,
  profile selection, backup contents, or date-format preference.

## Verification

- Python tooling suite: 806 tests passed.
- Added source-contract tests for locale registration, persistence validation,
  Settings selection, dashboard translation usage, and Gujarati/Hindi catalogue.
- Updated the existing dashboard month-label and notification shortcut source
  tests to account for locale-aware rendering.
- Flutter and Dart SDKs were not present in the environment. Dart formatting,
  Flutter analyzer, widget tests, and Android/iOS builds remain unverified.
