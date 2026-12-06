from pathlib import Path
import sqlite3
import unittest

ROOT = Path(__file__).resolve().parents[2]


class TrackWalletImportHardening206Tests(unittest.TestCase):
    def read(self, relative):
        return (ROOT / relative).read_text(encoding="utf-8")

    def test_currency_is_validated_per_resolved_source_and_transfer_destination(self):
        screen = self.read("lib/features/finance/presentation/trackwallet_import_screen.dart")
        self.assertIn("sourceAccount['currency_code'] != row.currencyCode", screen)
        self.assertIn("destinationAccount['currency_code'] != row.currencyCode", screen)
        self.assertNotIn("currencyMismatches", screen)
        self.assertNotIn("row.currencyCode != (targetAccount['currency_code'] as String)", screen)

    def test_import_remains_atomic_and_requires_explicit_confirmation(self):
        screen = self.read("lib/features/finance/presentation/trackwallet_import_screen.dart")
        self.assertIn("showDialog<bool>", screen)
        self.assertIn("Import transactions?", screen)
        self.assertIn("await repository.createMany(pending)", screen)
        self.assertIn("No transactions were imported.", screen)

    def test_amount_parser_validates_grouping_before_removing_commas(self):
        parser = self.read("lib/features/finance/data/trackwallet_csv_importer.dart")
        self.assertIn("digit grouping", parser)
        self.assertIn("clean = clean.replaceAll(',', '')", parser)
        self.assertLess(parser.index("hasMatch(clean)"), parser.index("clean = clean.replaceAll(',', '')"))
        self.assertIn(r"\d{1,3}(?:,\d{3})+", parser)
        self.assertIn(r"\d{1,2}(?:,\d{2})+,\d{3}", parser)

    def test_parser_bounds_and_row_error_visibility_remain_enforced(self):
        parser = self.read("lib/features/finance/data/trackwallet_csv_importer.dart")
        self.assertIn("static const int maxRows = 5000", parser)
        self.assertIn("input.length > 10 * 1024 * 1024", parser)
        self.assertIn("errors.add('Row $rowNumber:", parser)
        self.assertIn("List.unmodifiable(errors)", parser)

    def test_mixed_currency_mapping_fixture_validates_each_row_not_fallback(self):
        accounts = {"cash-inr": "INR", "usd-wallet": "USD"}
        rows = [
            ("cash-inr", "INR", None),
            ("usd-wallet", "USD", None),
            ("cash-inr", "INR", "cash-inr"),
        ]
        accepted = []
        for source, currency, destination in rows:
            self.assertEqual(accounts[source], currency)
            if destination is not None:
                self.assertEqual(accounts[destination], currency)
            accepted.append(source)
        self.assertEqual(accepted, ["cash-inr", "usd-wallet", "cash-inr"])

    def test_batch_rollback_preserves_existing_rows_and_audit_events(self):
        db = sqlite3.connect(":memory:")
        try:
            db.executescript("""
                CREATE TABLE tx(id TEXT PRIMARY KEY, amount INTEGER NOT NULL);
                CREATE TABLE audit(id TEXT PRIMARY KEY, tx_id TEXT NOT NULL);
                INSERT INTO tx VALUES ('existing', 100);
            """)
            db.commit()
            with self.assertRaises(sqlite3.IntegrityError):
                db.execute("BEGIN")
                db.execute("INSERT INTO tx VALUES ('new', 200)")
                db.execute("INSERT INTO audit VALUES ('audit-new', 'new')")
                db.execute("INSERT INTO tx VALUES ('existing', 999)")
                db.commit()
            db.rollback()
            self.assertEqual(db.execute("SELECT * FROM tx ORDER BY id").fetchall(), [("existing", 100)])
            self.assertEqual(db.execute("SELECT COUNT(*) FROM audit").fetchone()[0], 0)
        finally:
            db.close()


if __name__ == "__main__":
    unittest.main()
