from pathlib import Path
import re
import sqlite3
import unittest

ROOT = Path(__file__).resolve().parents[2]
REPO = ROOT / "lib/features/finance/data/ledger_repository.dart"


class LedgerOpeningBalanceSqliteIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        source = REPO.read_text(encoding="utf-8")
        start = source.index("Future<List<Map<String, Object?>>> partyOpeningBalances(")
        end = source.index("Future<List<Map<String, Object?>>> partySummaries()", start)
        method = source[start:end]
        match = re.search(r"return database\.rawQuery\('''(.*?)'''\s*,\s*\[cutoff, cutoff, partyId\]\);", method, re.S)
        if not match:
            raise AssertionError("Could not extract the production opening-balance SQL.")
        cls.sql = match.group(1)
        statement_start = source.index("Future<List<Map<String, Object?>>> partyStatement(")
        statement_end = source.index("Future<List<Map<String, Object?>>> partyOpeningBalances(", statement_start)
        statement_method = source[statement_start:statement_end]
        statement_prefix = "return database.rawQuery(" + chr(39) * 3
        if statement_prefix not in statement_method:
            raise AssertionError("Could not extract the production party-statement SQL.")
        cls.statement_sql = statement_method.split(statement_prefix, 1)[1].split(chr(39) * 3, 1)[0]
        cls.statement_sql = cls.statement_sql.replace("${entryFilters.join(' AND ')}", "e.party_id = ?")
        cls.statement_sql = cls.statement_sql.replace(
            "${settlementFilters.join(' AND ')}", "e.party_id = ? AND s.is_reversed = 0"
        )

    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.db.executescript("""
            CREATE TABLE ledger_parties (id TEXT PRIMARY KEY);
            CREATE TABLE accounts (id TEXT PRIMARY KEY, name TEXT);
            CREATE TABLE ledger_entries (
                id TEXT PRIMARY KEY, party_id TEXT, currency_code TEXT,
                direction TEXT, amount_minor INTEGER, settled_minor INTEGER,
                entry_date TEXT, note TEXT
            );
            CREATE TABLE ledger_settlements (
                id TEXT PRIMARY KEY, entry_id TEXT, amount_minor INTEGER,
                occurred_at TEXT, note TEXT, account_id TEXT,
                is_reversed INTEGER NOT NULL DEFAULT 0
            );
        """)
        self.db.execute("INSERT INTO ledger_parties VALUES ('p1')")
        self.db.execute(
            "INSERT INTO ledger_entries (id, party_id, currency_code, direction, amount_minor, settled_minor, entry_date) VALUES (?,?,?,?,?,?,?)",
            ("e1", "p1", "INR", "receivable", 10000, 0, "2026-01-01T00:00:00Z"),
        )
        self.db.execute(
            "INSERT INTO ledger_entries (id, party_id, currency_code, direction, amount_minor, settled_minor, entry_date) VALUES (?,?,?,?,?,?,?)",
            ("e2", "p1", "INR", "receivable", 5000, 0, "2026-01-05T00:00:00Z"),
        )
        self.db.execute(
            "INSERT INTO ledger_settlements (id, entry_id, amount_minor, occurred_at) VALUES (?,?,?,?)",
            ("s1", "e1", 3000, "2026-01-08T00:00:00Z"),
        )
        self.db.execute(
            "INSERT INTO ledger_entries (id, party_id, currency_code, direction, amount_minor, settled_minor, entry_date) VALUES (?,?,?,?,?,?,?)",
            ("e3", "p1", "INR", "payable", 7000, 0, "2026-01-02T00:00:00Z"),
        )
        self.db.execute(
            "INSERT INTO ledger_entries (id, party_id, currency_code, direction, amount_minor, settled_minor, entry_date) VALUES (?,?,?,?,?,?,?)",
            ("e4", "p1", "USD", "receivable", 2000, 0, "2026-01-02T00:00:00Z"),
        )
        self.db.commit()

    def tearDown(self):
        self.db.close()

    def query(self, cutoff="2026-01-10T00:00:00Z"):
        return self.db.execute(self.sql, (cutoff, cutoff, "p1")).fetchall()

    def test_opening_balance_calculates_entries_less_prior_settlements(self):
        rows = {(row[0], row[1]): row[2] for row in self.query()}
        self.assertEqual(rows[("INR", "receivable")], 12000)
        self.assertEqual(rows[("INR", "payable")], 7000)
        self.assertEqual(rows[("USD", "receivable")], 2000)

    def test_opening_balance_cutoff_excludes_activity_on_start_date(self):
        rows = {(row[0], row[1]): row[2] for row in self.query("2026-01-08T00:00:00Z")}
        self.assertEqual(rows[("INR", "receivable")], 15000)

    def test_later_settlement_reduces_opening_balance_after_its_timestamp(self):
        self.db.execute(
            "INSERT INTO ledger_settlements (id, entry_id, amount_minor, occurred_at) VALUES (?,?,?,?)",
            ("s2", "e2", 2000, "2026-01-09T00:00:00Z"),
        )
        rows = {(row[0], row[1]): row[2] for row in self.query()}
        self.assertEqual(rows[("INR", "receivable")], 10000)

    def test_currency_and_direction_are_never_combined(self):
        rows = {(row[0], row[1]): row[2] for row in self.query()}
        self.assertNotEqual(rows[("INR", "receivable")], 19000)
        self.assertEqual(len(rows), 3)


    def test_statement_tie_breaker_places_entry_before_settlement(self):
        self.db.execute(
            "INSERT INTO ledger_settlements (id, entry_id, amount_minor, occurred_at) VALUES (?,?,?,?)",
            ("a_settlement", "e1", 1000, "2026-01-05T00:00:00Z"),
        )
        self.db.execute(
            "UPDATE ledger_entries SET entry_date = ? WHERE id = ?",
            ("2026-01-05T00:00:00Z", "e1"),
        )
        rows = self.db.execute(self.statement_sql, ("p1", "p1")).fetchall()
        same_time = [row for row in rows if row[0] == "2026-01-05T00:00:00Z"]
        self.assertEqual([row[1] for row in same_time], ["entry", "entry", "settlement"])

    def test_statement_excludes_reversed_settlements_from_activity(self):
        self.db.execute(
            "INSERT INTO ledger_settlements (id, entry_id, amount_minor, occurred_at, is_reversed) VALUES (?,?,?,?,?)",
            ("reversed_s", "e1", 9000, "2026-01-06T00:00:00Z", 1),
        )
        rows = self.db.execute(self.statement_sql, ("p1", "p1")).fetchall()
        self.assertNotIn("reversed_s", {row[7] for row in rows})

    def test_opening_plus_period_activity_reconciles_to_closing_balance(self):
        cutoff = "2026-01-01T00:00:00Z"
        opening = {(r[0], r[1]): r[2] for r in self.query(cutoff)}
        rows = self.db.execute(self.statement_sql, ("p1", "p1")).fetchall()
        closing = dict(opening)
        for row in rows:
            key = (row[4], row[2])
            closing[key] = closing.get(key, 0) + (row[3] if row[1] == "entry" else -row[3])
        self.assertEqual(closing[("INR", "receivable")], 12000)
        self.assertEqual(closing[("INR", "payable")], 7000)
        self.assertEqual(closing[("USD", "receivable")], 2000)


if __name__ == "__main__":
    unittest.main()
