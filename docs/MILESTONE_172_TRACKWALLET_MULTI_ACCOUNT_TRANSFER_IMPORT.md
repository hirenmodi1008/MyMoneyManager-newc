# Milestone 172: TrackWallet-style multi-account and transfer CSV import

## What changed

- CSV parsing recognizes explicit `From Account` / `Source Account` and
  `To Account` / `Destination Account` columns, plus common transfer type labels.
- Transfer rows are accepted only when both sides are named and the names differ.
  The importer does not infer transfers from positive/negative amounts.
- The review screen exposes a CSV-account-to-app-account mapping for every
  distinct source/destination/account name found in the parsed rows.
- Ordinary income and expense rows use their CSV account mapping when present;
  rows without an account name continue to use the selected fallback account.
  An unmatched named account stops the import rather than silently falling back.
- Transfer source and destination must map to two different active app accounts
  with the same currency as the CSV row.
- Transfer rows are saved as `kind=transfer`, with the mapped destination
  account and no category.
- Duplicate matching now includes both account IDs for transfers, along with
  kind, amount, local calendar day and normalized note.
- New rows and audit events continue to commit through the single atomic
  `createMany` batch introduced in Milestone 171.

## Important boundaries

This is a flexible common-column CSV importer, not a verified parser for an
undocumented official TrackWallet export schema. No real TrackWallet CSV sample
was supplied, so exact compatibility is not claimed. Header names outside the
recognized aliases still need to be mapped by a future configurable importer.
The existing 5,000-row file limit remains. The UI's account mapping is review
input; all mapped accounts and currencies are checked again before persistence.
The import remains all-or-nothing for new rows.

## Verification

- Python tooling suite: 839 tests passed.
- SQLite fixture confirms transfer duplicate lookup distinguishes destination
  accounts.
- Flutter/Dart analyzer and widget tests were not run because the SDK is not
  available in this environment.
- Android/iOS builds and real-device import testing remain pending.
