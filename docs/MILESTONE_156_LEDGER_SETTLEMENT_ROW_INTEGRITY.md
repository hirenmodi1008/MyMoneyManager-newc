# Milestone 156: Ledger settlement row integrity

Extended the read-only Financial Integrity Audit with two findings:

- `ledger_settlement_amount_out_of_bounds` reports settlement amounts that are zero/negative or individually exceed the parent ledger entry amount. It includes active and reversed rows.
- `ledger_settlement_entry_missing` reports settlement rows whose parent ledger entry is missing, including orphan rows that an inner join would otherwise hide.

Added SQLite fixture tests for zero, negative, over-entry, valid reversed, and missing-parent cases. No financial data is repaired or mutated by the audit.
