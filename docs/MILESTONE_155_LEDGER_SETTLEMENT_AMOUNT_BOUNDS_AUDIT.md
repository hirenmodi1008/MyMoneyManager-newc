# Milestone 155: Ledger settlement amount bounds audit

Extended the read-only Financial Integrity Audit with two ledger-entry checks:

- `ledger_active_settlement_overpayment`: detects when the sum of non-reversed settlements exceeds the ledger entry amount. Reversed settlements are excluded from the sum.
- `ledger_settled_amount_out_of_bounds`: detects stored settled amounts below zero or above the ledger entry amount.

Both checks report the ledger entry ID and do not modify records. Python tests execute the extracted SQL against SQLite fixtures. These tests validate the query behavior, not Flutter/Dart runtime integration.
