import re
import sqlite3
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/finance_repositories.dart"


class LedgerLinkedTransactionMutationGuardTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = REPOSITORY.read_text(encoding="utf-8")
        cls.repository = cls.source[
            cls.source.index("class TransactionRepository"):
        ]
        helper_start = cls.repository.index("Future<void> _ensureNotLedgerSettlementLinked(")
        helper_end = cls.repository.index("Future<void> create(", helper_start)
        cls.helper = cls.repository[helper_start:helper_end]

    def _method(self, signature, next_signature):
        start = self.repository.index(signature)
        end = self.repository.index(next_signature, start)
        return self.repository[start:end]

    def test_guard_query_covers_original_and_generated_reversal_rows(self):
        self.assertIn("s.transaction_id = ? OR reversal.id = ?", self.helper)
        self.assertIn("reversal.reference_code = 'ledger-reversal:' || s.id", self.helper)
        self.assertIn("LIMIT 1", self.helper)
        self.assertIn("ledger settlement", self.helper.lower())

    def test_all_generic_mutation_paths_call_guard_before_writing(self):
        methods = [
            self._method("Future<void> updateFinancialDetails(", "Future<void> updateDetails("),
            self._method("Future<void> updateDetails(", "Future<List<Map<String, Object?>>> listDeleted("),
            self._method("Future<void> softDelete(", "\n  }\n}"),
        ]
        for method in methods:
            self.assertIn("_ensureNotLedgerSettlementLinked(txn, id)", method)
            self.assertLess(
                method.index("_ensureNotLedgerSettlementLinked(txn, id)"),
                method.index("await txn.update("),
            )

    def test_exact_guard_sql_blocks_original_and_reversal_but_not_unrelated(self):
        connection = sqlite3.connect(":memory:")
        connection.executescript("""
            CREATE TABLE ledger_settlements (id TEXT PRIMARY KEY, transaction_id TEXT);
            CREATE TABLE money_transactions (id TEXT PRIMARY KEY, reference_code TEXT);
            INSERT INTO ledger_settlements VALUES ('settle-1', 'original-1');
            INSERT INTO ledger_settlements VALUES ('settle-2', 'original-2');
            INSERT INTO money_transactions VALUES ('reverse-1', 'ledger-reversal:settle-1');
            INSERT INTO money_transactions VALUES ('reverse-2', 'ledger-reversal:settle-2');
            INSERT INTO money_transactions VALUES ('ordinary-1', 'manual-reference');
        """)
        sql_match = re.search(r"final links = await executor\.rawQuery\('''(.*?)'''", self.helper, re.S)
        self.assertIsNotNone(sql_match)
        sql = sql_match.group(1)
        for linked_id in ("original-1", "original-2", "reverse-1", "reverse-2"):
            result = connection.execute(sql, (linked_id, linked_id)).fetchall()
            self.assertTrue(result, linked_id)
        self.assertEqual([], connection.execute(sql, ("ordinary-1", "ordinary-1")).fetchall())
        connection.close()

    def test_guard_is_inside_database_transaction_for_each_path(self):
        for signature, next_signature in [
            ("Future<void> updateFinancialDetails(", "Future<void> updateDetails("),
            ("Future<void> updateDetails(", "Future<List<Map<String, Object?>>> listDeleted("),
            ("Future<void> softDelete(", "\n  }\n}"),
        ]:
            method = self._method(signature, next_signature)
            self.assertIn("database.transaction((txn) async", method)
            self.assertIn("_ensureNotLedgerSettlementLinked(txn, id)", method)


if __name__ == "__main__":
    unittest.main()
