# Milestone 174: Bank SMS account mapping and transaction timestamp suggestions

## What changed

- Finance schema advanced from v13 to v14.
- Added optional `account_last4` metadata to each profile account. Existing
  account rows are preserved by an additive migration; existing rows receive
  a null suffix until the user chooses to add one.
- Account creation accepts an optional four-digit suffix. Existing active
  accounts can add, change, or clear the suffix from the account actions menu.
- The repository validates that a supplied suffix contains exactly four
  digits. Full account numbers are not requested or stored by this feature.
- SMS import loads active profile accounts. When the parsed suffix matches
  exactly one account suffix, that account is suggested. Zero or multiple
  matches do not silently choose an account.
- The user must explicitly confirm an account in the review screen before
  continuing. The selected account ID is only a prefill for the normal
  transaction entry screen; the user can still change it there.
- The parser can suggest a local date and time only when it finds both a
  supported date and an explicit time. Supported forms include ISO
  `YYYY-MM-DD`, Indian `DD/MM/YYYY` or `DD-MM-YYYY`, and `DD Mon YYYY`,
  combined with 24-hour or AM/PM time.
- Impossible calendar dates are rejected. If date or time is missing or
  unsupported, the app does not invent one and leaves the transaction entry
  screen's normal date/time default in place.
- Suggested date/time is passed to the ordinary editable transaction form.
  It remains editable using the existing date and time pickers, and is stored
  through the existing UTC timestamp conversion when the user saves.

## Privacy and correctness boundaries

- Account suffix is optional metadata stored in the encrypted per-profile
  finance database. It is not a full bank account number.
- Account suffix matching is exact. It is only a suggestion, never proof of
  account ownership or bank identity.
- Duplicate suffixes are allowed; when more than one account matches, no
  automatic account selection is made.
- SMS is still pasted manually. The app does not read the inbox, monitor SMS
  in the background, or create transactions automatically.
- The parsed timestamp has no bank-supplied timezone offset. It is treated as
  device-local time for review, and the user must verify it.
- Date/time parsing is intentionally conservative and may not recognize every
  bank template. Unsupported messages should be entered manually or corrected
  in the review form.

## Verification

- Python tooling suite: 848 tests passed.
- SQLite fixture confirms the additive v13-to-v14 column migration preserves
  existing account data and allows a suffix to be added.
- Added Flutter parser tests for numeric and named dates, 24-hour and AM/PM
  times, missing date/time, and impossible dates. These were not executed
  because Flutter/Dart SDK is unavailable.
- Flutter analyzer, widget tests, Android/iOS builds, and real-device SMS
  validation remain pending.
