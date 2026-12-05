# Milestone 111: Ledger Settlement History

## User-facing change

The Person & Company Ledger now keeps a separate record for every partial or full settlement instead of retaining only a cumulative `settled_minor` number.

Each settlement records:
- A unique settlement ID
- The ledger entry it belongs to
- The amount in minor currency units
- The settlement timestamp in UTC
- An optional note

The repository writes the settlement-history row and updates the ledger entry's cumulative settled amount in the same SQLite transaction. If either operation fails, the transaction does not leave the entry total updated without its history row.

The Ledger screen loads settlement history and displays each payment/receipt under its corresponding entry. Entries without settlements show an explicit empty-history message.

## Database

Finance schema version advances from 10 to 11. Existing profiles receive the new `ledger_settlements` table and an index ordered by entry and settlement date. Existing ledger entries are preserved; no historic settlement rows are fabricated from the old cumulative settled amount.

## Scope and limitations

This milestone adds auditable settlement history. It does not yet link settlements to bank/cash account transactions, and it does not infer historical payment dates or notes. Existing cumulative settled balances remain as-is. No unrelated Backup/Restore code was changed.

## Validation

- Focused Python source-contract tests: 5/5 passed.
- Full Python tooling suite: 554/554 passed.
- Native C++ host tests: 14/14 passed.
- Flutter/Dart tests, analyzer, Android/iOS builds, and device testing: not run unless explicitly reported otherwise.
