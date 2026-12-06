from pathlib import Path
import unittest
import sqlite3

ROOT = Path(__file__).resolve().parents[2]


class TrackWalletImportAtomicityTests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text(encoding="utf-8")

    def test_transaction_repository_exposes_bounded_atomic_batch_insert(self):
        source = self.read("lib/features/finance/data/finance_repositories.dart")
        self.assertIn("Future<void> createMany(", source)
        self.assertIn("List<MoneyTransactionRecord> transactions,", source)
        self.assertIn("await database.transaction((txn) async {", source)
        self.assertIn("for (final transaction in transactions)", source)
        self.assertIn("await _insertValidated(txn, transaction, createdAt)", source)
        self.assertIn("transactions.length > 5000", source)

    def test_single_transaction_creation_uses_same_validation_path(self):
        source = self.read("lib/features/finance/data/finance_repositories.dart")
        self.assertIn("Future<void> create(MoneyTransactionRecord transaction) async {\n    await createMany([transaction]);", source)
        self.assertIn("Future<void> _insertValidated(", source)
        self.assertIn("await executor.insert('audit_events'", source)

    def test_import_duplicate_check_is_database_side_and_not_page_limited(self):
        source = self.read("lib/features/finance/presentation/trackwallet_import_screen.dart")
        self.assertIn("database.rawQuery", source)
        self.assertIn("WHERE is_deleted = 0", source)
        self.assertIn("AND occurred_at >= ?", source)
        self.assertIn("AND occurred_at < ?", source)
        self.assertNotIn("repository.list(limit: 5000)", source)

    def test_import_commits_pending_rows_as_one_batch(self):
        source = self.read("lib/features/finance/presentation/trackwallet_import_screen.dart")
        self.assertIn("final pending = <MoneyTransactionRecord>[]", source)
        self.assertIn("await repository.createMany(pending)", source)
        self.assertNotIn("await repository.create(MoneyTransactionRecord(", source)
        self.assertIn("No transactions were imported.", source)

    def test_csv_parser_has_a_bounded_row_count(self):
        source = self.read("lib/features/finance/data/trackwallet_csv_importer.dart")
        self.assertIn("static const int maxRows = 5000", source)
        self.assertIn("table.length - 1 > maxRows", source)
        self.assertIn("Split the file into smaller imports.", source)

    def test_atomic_import_warning_is_localized(self):
        source = self.read("lib/core/localization/app_strings.dart")
        key = "'Import is atomic: if a new row fails validation or saving, none of the new rows are committed. Existing duplicates are skipped.'"
        self.assertGreaterEqual(source.count(key), 2)

    def test_indexed_duplicate_lookup_finds_old_rows_beyond_5000_recent_records(self):
        connection = sqlite3.connect(":memory:")
        try:
            connection.execute("""CREATE TABLE money_transactions (
                id TEXT PRIMARY KEY, is_deleted INTEGER, account_id TEXT,
                kind TEXT, amount_minor INTEGER, occurred_at TEXT, note TEXT
            )""")
            # Insert 5,000 newer records first, then an older exact duplicate.
            for index in range(5000):
                connection.execute(
                    "INSERT INTO money_transactions VALUES (?, 0, 'cash', 'expense', 25000, ?, 'Groceries')",
                    (f"new-{index}", f"2026-12-{(index % 28) + 1:02d}T10:00:00.000Z"),
                )
            connection.execute(
                "INSERT INTO money_transactions VALUES ('old-duplicate', 0, 'cash', 'expense', 25000, '2020-01-05T00:00:00.000Z', 'Groceries')"
            )
            rows = connection.execute("""
                SELECT note FROM money_transactions
                WHERE is_deleted = 0 AND account_id = ? AND kind = ?
                  AND amount_minor = ? AND occurred_at >= ? AND occurred_at < ?
            """, ("cash", "expense", 25000,
                  "2020-01-05T00:00:00.000Z", "2020-01-06T00:00:00.000Z")).fetchall()
            self.assertEqual([("Groceries",)], rows)
        finally:
            connection.close()

    def test_local_day_duplicate_window_is_start_inclusive_end_exclusive(self):
        connection = sqlite3.connect(":memory:")
        try:
            connection.execute("CREATE TABLE money_transactions (occurred_at TEXT, note TEXT)")
            connection.executemany(
                "INSERT INTO money_transactions VALUES (?, ?)",
                [
                    ("2026-06-01T00:00:00.000Z", "start"),
                    ("2026-06-01T23:59:59.999Z", "end-of-day"),
                    ("2026-06-02T00:00:00.000Z", "next-day"),
                ],
            )
            rows = connection.execute(
                "SELECT note FROM money_transactions WHERE occurred_at >= ? AND occurred_at < ? ORDER BY occurred_at",
                ("2026-06-01T00:00:00.000Z", "2026-06-02T00:00:00.000Z"),
            ).fetchall()
            self.assertEqual([("start",), ("end-of-day",)], rows)
        finally:
            connection.close()

    def test_sqlite_batch_rollback_leaves_no_partial_transactions_or_audit_events(self):
        connection = sqlite3.connect(":memory:")
        try:
            connection.execute("CREATE TABLE money_transactions (id TEXT PRIMARY KEY, amount_minor INTEGER)")
            connection.execute("CREATE TABLE audit_events (id TEXT PRIMARY KEY, entity_id TEXT)")
            connection.execute("INSERT INTO money_transactions VALUES ('existing', 100)")
            connection.commit()
            with self.assertRaises(sqlite3.IntegrityError):
                connection.execute("BEGIN")
                connection.execute("INSERT INTO money_transactions VALUES ('new-row', 250)")
                connection.execute("INSERT INTO audit_events VALUES ('audit-new-row', 'new-row')")
                connection.execute("INSERT INTO money_transactions VALUES ('existing', 999)")
                connection.commit()
            connection.rollback()
            self.assertEqual(
                connection.execute("SELECT id FROM money_transactions ORDER BY id").fetchall(),
                [("existing",)],
            )
            self.assertEqual(connection.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0], 0)
        finally:
            connection.close()


    def test_csv_importer_recognizes_explicit_transfer_and_account_columns(self):
        source = self.read("lib/features/finance/data/trackwallet_csv_importer.dart")
        self.assertIn("'from account', 'source account', 'transfer from', 'from wallet'", source)
        self.assertIn("'to account', 'destination account', 'transfer to', 'to wallet'", source)
        self.assertIn("return 'transfer'", source)
        self.assertIn("Transfer rows require explicit From Account and To Account columns.", source)
        self.assertIn("Transfer source and destination accounts must be different.", source)

    def test_import_screen_maps_both_transfer_accounts_and_checks_currency(self):
        source = self.read("lib/features/finance/presentation/trackwallet_import_screen.dart")
        self.assertIn("final Map<String, String> _accountMappings", source)
        self.assertIn("row.destinationAccountName", source)
        self.assertIn("mappedSource == mappedDestination", source)
        self.assertIn("destinationAccount['currency_code'] != row.currencyCode", source)
        self.assertIn("destination_account_id IS ?", source)
        self.assertIn("destinationAccountId: mappedDestination", source)
        self.assertIn("await repository.createMany(pending)", source)

    def test_transfer_duplicate_fingerprint_includes_both_accounts(self):
        source = self.read("lib/features/finance/presentation/trackwallet_import_screen.dart")
        self.assertIn("String? destinationAccountId", source)
        self.assertIn("'$accountId|${destinationAccountId ?? ''}|$kind|$amountMinor|$day|", source)

    def test_sqlite_transfer_duplicate_lookup_distinguishes_destination_accounts(self):
        connection = sqlite3.connect(":memory:")
        try:
            connection.execute("""CREATE TABLE money_transactions (
                id TEXT PRIMARY KEY, is_deleted INTEGER, account_id TEXT,
                destination_account_id TEXT, kind TEXT, amount_minor INTEGER,
                occurred_at TEXT, note TEXT
            )""")
            connection.executemany(
                "INSERT INTO money_transactions VALUES (?, 0, 'bank-a', ?, 'transfer', 10000, '2026-05-01T10:00:00.000Z', 'Move')",
                [('to-b', 'bank-b'), ('to-c', 'bank-c')],
            )
            rows = connection.execute("""
                SELECT note FROM money_transactions
                WHERE is_deleted = 0 AND account_id = ?
                  AND destination_account_id IS ? AND kind = ?
                  AND amount_minor = ? AND occurred_at >= ? AND occurred_at < ?
            """, ('bank-a', 'bank-b', 'transfer', 10000,
                  '2026-05-01T00:00:00.000Z', '2026-05-02T00:00:00.000Z')).fetchall()
            self.assertEqual([('Move',)], rows)
        finally:
            connection.close()


if __name__ == "__main__":
    unittest.main()
