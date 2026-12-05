# Milestone 113: Party-wise Ledger Summary and Search

## User-facing changes
- Added a repository summary query grouped by active party and currency.
- Summary reports receivable outstanding, payable outstanding, amounts received, amounts paid, and entry count.
- Parties without ledger entries remain visible with zero totals.
- Added ledger search across party/company names and entry notes. The search filters both the party summary and detailed outstanding-entry list.
- Existing settlement recording and settlement history behavior is retained.

## Accounting behavior
- Outstanding values are calculated as `amount_minor - settled_minor` for each entry.
- Receivable and payable amounts are kept separate. They are not netted together.
- Received and paid totals use the settled amount recorded against their respective ledger direction.
- Results are scoped to the active profile database and exclude archived parties.
- A party with entries in more than one currency appears once per currency. Currency amounts are never combined.

## Validation
- Party summary tests: 4 passed.
- Existing settlement history tests: 7 passed.
- Full Python tooling suite: 560 passed.
- Native C++ host tests: 14 passed.
- Flutter and Dart SDKs were unavailable, so Dart formatting, analyzer, Flutter tests, APK build, and device testing were not run.

## Scope
This milestone changes ledger reporting and search only. It does not modify database schema, settlement accounting, backup/restore, or native filesystem behavior.
