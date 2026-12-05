# Person & Company Ledger milestone

Adds profile-scoped `ledger_parties` and `ledger_entries` tables (schema v4), a `LedgerRepository`, a Person & Company Ledger screen, and a dashboard shortcut.

Supported: create Person or Company parties; record receivable/payable entries in INR; record partial/full settlements with over-settlement validation; show outstanding totals; keep data in the active profile database.

Accounting boundary: ledger entries do not automatically create cash/bank transactions. When money is actually received or paid, record the corresponding Income/Expense transaction separately. This avoids silently double-counting cash flow. Settlement is stored as a cumulative settled amount, not as a detailed payment-event history. Due-date reminders, multi-currency UI, party editing/archive, and payment-event audit are not included yet.

Schema v3 -> v4 migration creates the tables and index. Back up profile data before testing schema upgrades. Flutter build/analyzer/tests were not run because Flutter SDK is unavailable in the authoring environment.
