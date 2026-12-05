# Finance Database Schema & Repository Foundation

## Added
- Per-profile SQLCipher schema version 2.
- Tables: `accounts`, `categories`, `money_transactions`,
  `transaction_attachments`, and `audit_events`, plus profile metadata.
- Foreign keys and CHECK constraints for transaction types, positive minor-unit
  amounts, account relationships, and transfer source/destination validation.
- Indexes for date, account, category, transaction kind, and attachments.
- SQLCipher database handle operations: insert, query, update, delete, execute,
  rawQuery, and transaction, all scoped to the owning profile handle.
- Account, Category, and Transaction repositories with profile ownership checks.
- Transaction amounts are integer minor units, not floating-point values.
- Transfer is represented as one logical record with source and destination
  accounts. Cashflow aggregation deliberately excludes transfers from income
  and expense totals.

## Schema limitations and design notes
- Currency defaults to INR, but currency code is stored per record.
- This milestone does not implement account balance calculation, reconciliation,
  double-entry accounting, budgets, ledgers, recurring transactions, or reports.
- Transfer rows require two different account IDs. External person/company transfer
  workflows and multi-currency exchange rates are not implemented yet.
- Attachments table stores encrypted relative paths only; attachment encryption
  and file lifecycle are a later milestone.
- Schema version is now 2. Existing version-1 databases need a carefully tested
  migration; the current migration only creates the audit table and does not
  retrofit all finance tables into an already-created v1 database. Existing users
  should back up before any upgrade until migration tests are complete.

## Validation
- ZIP integrity checked.
- Flutter SDK was not available. `flutter analyze`, unit tests, migration tests,
  and Android/iOS device builds have not been run.
