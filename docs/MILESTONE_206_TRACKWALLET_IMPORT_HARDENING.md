# Milestone 206: TrackWallet CSV Import Hardening

## Scope and baseline

- Baseline: `MyMoneyManager_Milestone_205_Backup_Restore_Compensation.zip`.
- Read the complete permanent project plan before implementation.
- This milestone hardens the existing flexible CSV importer. It does not claim that the app parses an official TrackWallet export schema because no real TrackWallet export sample was supplied.

## Findings and fixes

1. **Mixed-account currency validation:** the import screen had a global currency comparison against the fallback account before resolving each row's mapped account. That incorrectly rejected a CSV containing rows mapped to multiple active accounts with different currencies. Removed that redundant global check. Each row is now validated against its resolved source account, and transfer rows are also validated against the mapped destination account. The fallback account applies only to rows with no CSV account name.
2. **Unsafe comma normalization:** the amount parser previously deleted all commas before validating the number. Malformed grouping could therefore change the interpreted amount. It now validates digit grouping first and only then removes separators. Accepted forms include ungrouped digits, Western grouping (`1,234,567.89`) and Indian grouping (`12,34,567.89`). Malformed grouping and more than two decimal places are rejected. INR/Rs/₹ prefixes, leading signs and accounting parentheses are supported within the validated format.

## Existing safeguards retained

- CSV size limit: 10 MB.
- Data-row limit: 5,000.
- UTF-8 decoding, UTF-8 BOM handling, quoted fields and escaped quotes.
- Consistent column counts are required.
- Invalid rows remain visible in the preview error list and are not silently imported.
- Date and Amount columns are mandatory; date parsing supports ISO-style dates and numeric `DD/MM/YYYY` (also `DD.MM.YYYY` and `DD-MM-YYYY`). Ambiguous numeric dates are interpreted as day/month/year.
- Preview and explicit confirmation are required before financial writes.
- Account mapping is resolved per row; transfer rows require distinct mapped source and destination accounts in the same currency.
- Duplicate detection searches the full matching local-day interval in SQLite and includes source account, destination account, kind, amount and normalized description.
- Confirmed new rows are committed through `TransactionRepository.createMany` in one database transaction. A failed insert/validation rolls back the batch and its audit events.

## Recognized CSV headers

Header normalization lowercases names, trims whitespace, converts underscores/hyphens to spaces and collapses repeated whitespace. Recognized aliases:

| Field | Accepted normalized headers |
|---|---|
| Date | `date`, `transaction date`, `occurred at`, `datetime`, `time` |
| Amount | `amount`, `transaction amount`, `value`, `sum` |
| Type | `type`, `transaction type`, `kind`, `income/expense`, `transaction` |
| Description | `description`, `note`, `notes`, `merchant`, `payee`, `title`, `name` |
| Account | `account`, `account name`, `wallet`, `payment account` |
| Transfer source | `from account`, `source account`, `transfer from`, `from wallet` |
| Transfer destination | `to account`, `destination account`, `transfer to`, `to wallet` |
| Category | `category`, `category name` |
| Currency | `currency`, `currency code` |

Missing currency defaults to `INR`. Missing type is inferred from the amount sign (negative means expense, non-negative means income). Transfer type is not inferred from amount sign: explicit transfer type and both account sides are required.

The repository example at `docs/trackwallet_import_template.csv` is an app-supported example, not an official TrackWallet export sample. Header aliases above are the exact implemented common-column variants; other headers require a future mapping feature or a transformed CSV.

## Tests and validation

- Added Dart unit tests for ungrouped/Western/Indian amount formats, currency prefixes, negative and parenthesized amounts, malformed grouping, excess precision, BOM, quoted commas, multi-currency rows, invalid dates, unclosed quotes and inconsistent columns.
- Added six Python source/SQLite contract tests for per-row currency validation, explicit confirmation, atomic batch boundaries, grouping validation order, import limits/error visibility, mixed-currency account mapping and rollback behavior.
- Focused Python import test selection: **76 passed**.
- Full Python tooling suite: **1,046 passed, 0 failed**.
- Repeated full suite with `-W always::ResourceWarning` and `PYTHONTRACEMALLOC=5`: **1,046 passed, 0 failed, 0 ResourceWarnings**.
- Flutter/Dart SDK is unavailable in this environment. The new Dart tests were added but could not be executed; Dart formatting/analyzer, Android/iOS builds, native compilation and device import tests remain pending.
- Existing Python tooling tests intentionally exercise fake device/build commands and emit simulated diagnostic output. Those are test fixtures, not evidence of a real Android device or build.

## Compatibility and safety boundary

- No real TrackWallet CSV sample was provided, so official TrackWallet compatibility is **not verified**.
- The importer is a common-header CSV importer with the exact aliases listed above.
- PDF review/extraction is a separate candidate workflow and is not a guarantee of automatic TrackWallet PDF transaction import.
- No import is auto-saved during parsing or preview. No existing financial rows are modified by this hardening.
