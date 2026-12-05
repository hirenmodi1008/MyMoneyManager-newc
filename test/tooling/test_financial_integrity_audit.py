import pathlib
import re
import sqlite3
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
REPOSITORY = ROOT / "lib/features/finance/data/finance_repositories.dart"


def audit_queries():
    source = REPOSITORY.read_text()
    start = source.index("class FinancialIntegrityAuditRepository")
    end = source.index("class AccountRepository", start)
    block = source[start:end]
    matches = re.findall(
        r"await collect\('{3}(.*?)'{3}\s*,\s*'([^']+)'",
        block,
        re.S,
    )
    if len(matches) != 29:
        raise AssertionError(f"Expected 29 audit queries, found {len(matches)}")
    return {code: sql for sql, code in matches}


class FinancialIntegrityAuditTests(unittest.TestCase):
    def test_account_opening_balance_requires_integer_minor_units_and_valid_currency(self):
        sql = audit_queries()["account_opening_balance_value_invalid"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE accounts(
              id TEXT, opening_balance_minor, currency_code TEXT
            );
            INSERT INTO accounts VALUES
              ('valid', 12500, 'INR'),
              ('fractional', 12.5, 'INR'),
              ('bad_currency', 100, 'inr'),
              ('null_opening', NULL, 'USD');
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"fractional", "bad_currency", "null_opening"},
        )

    def test_active_transaction_balance_contributions_require_valid_values(self):
        sql = audit_queries()["account_transaction_balance_contribution_invalid"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE money_transactions(
              id TEXT, amount_minor, kind TEXT, currency_code TEXT,
              is_deleted INTEGER
            );
            INSERT INTO money_transactions VALUES
              ('valid_income', 100, 'income', 'INR', 0),
              ('valid_transfer', 250, 'transfer', 'USD', 0),
              ('fractional', 10.5, 'expense', 'INR', 0),
              ('zero', 0, 'income', 'INR', 0),
              ('bad_kind', 100, 'adjustment', 'INR', 0),
              ('bad_currency', 100, 'expense', 'usd', 0),
              ('deleted_bad', 10.5, 'unknown', 'bad', 1);
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"fractional", "zero", "bad_kind", "bad_currency"},
        )

    def test_ledger_settled_total_uses_non_reversed_history(self):
        sql = audit_queries()["ledger_settled_total_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, settled_minor INTEGER);
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, amount_minor INTEGER, is_reversed INTEGER
            );
            INSERT INTO ledger_entries VALUES ('ok', 100), ('bad', 90);
            INSERT INTO ledger_settlements VALUES
              ('s1','ok',100,0), ('s2','ok',30,1),
              ('s3','bad',80,0);
        """)
        self.assertEqual([row[0] for row in db.execute(sql).fetchall()], ["bad"])

    def test_active_settlement_history_cannot_exceed_entry_amount(self):
        sql = audit_queries()["ledger_active_settlement_overpayment"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, amount_minor INTEGER);
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, amount_minor INTEGER, is_reversed INTEGER
            );
            INSERT INTO ledger_entries VALUES ('within_limit',100), ('overpaid',100);
            INSERT INTO ledger_settlements VALUES
              ('a','within_limit',60,0), ('b','within_limit',40,0),
              ('c','overpaid',70,0), ('d','overpaid',50,0),
              ('reversed','within_limit',500,1);
        """)
        self.assertEqual(
            [row[0] for row in db.execute(sql).fetchall()], ["overpaid"]
        )

    def test_stored_settled_amount_bounds_are_audited(self):
        sql = audit_queries()["ledger_settled_amount_out_of_bounds"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, amount_minor INTEGER, settled_minor INTEGER);
            INSERT INTO ledger_entries VALUES
              ('valid_zero',100,0), ('valid_full',100,100),
              ('negative',100,-1), ('above_total',100,101),
              ('null_settled',100,NULL);
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"negative", "above_total", "null_settled"},
        )


    def test_individual_settlement_amount_bounds_include_reversed_rows(self):
        sql = audit_queries()["ledger_settlement_amount_out_of_bounds"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, amount_minor INTEGER);
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, amount_minor INTEGER, is_reversed INTEGER
            );
            INSERT INTO ledger_entries VALUES ('e',100), ('small',40);
            INSERT INTO ledger_settlements VALUES
              ('valid','e',100,0), ('negative','e',-1,0),
              ('zero','e',0,0), ('too_large','e',101,1),
              ('valid_reversed','small',40,1);
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"negative", "zero", "too_large"},
        )

    def test_settlement_with_missing_ledger_entry_is_reported(self):
        sql = audit_queries()["ledger_settlement_entry_missing"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT);
            CREATE TABLE ledger_settlements(id TEXT, entry_id TEXT);
            INSERT INTO ledger_entries VALUES ('present');
            INSERT INTO ledger_settlements VALUES
              ('valid','present'), ('orphan','missing');
        """)
        self.assertEqual(
            [row[0] for row in db.execute(sql).fetchall()], ["orphan"]
        )

    def test_ledger_entry_missing_party_reference_is_reported(self):
        sql = audit_queries()["ledger_entry_party_missing"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, party_id TEXT);
            CREATE TABLE ledger_parties(id TEXT);
            INSERT INTO ledger_parties VALUES ('present');
            INSERT INTO ledger_entries VALUES
              ('valid','present'), ('orphan_party','missing');
        """)
        self.assertEqual(
            [row[0] for row in db.execute(sql).fetchall()],
            ["orphan_party"],
        )

    def test_settlement_parent_party_reference_is_reported(self):
        sql = audit_queries()["ledger_settlement_party_missing"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, party_id TEXT);
            CREATE TABLE ledger_parties(id TEXT);
            CREATE TABLE ledger_settlements(id TEXT, entry_id TEXT);
            INSERT INTO ledger_parties VALUES ('present');
            INSERT INTO ledger_entries VALUES
              ('valid_entry','present'), ('bad_entry','missing');
            INSERT INTO ledger_settlements VALUES
              ('valid_settlement','valid_entry'),
              ('bad_party_settlement','bad_entry');
        """)
        self.assertEqual(
            [row[0] for row in db.execute(sql).fetchall()],
            ["bad_party_settlement"],
        )

    def test_settlement_account_reference_detects_missing_but_allows_legacy_null(self):
        sql = audit_queries()["ledger_settlement_account_missing"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE accounts(id TEXT);
            CREATE TABLE ledger_settlements(id TEXT, account_id TEXT);
            INSERT INTO accounts VALUES ('present');
            INSERT INTO ledger_settlements VALUES
              ('valid','present'), ('legacy_null',NULL), ('missing','absent');
        """)
        self.assertEqual(
            [row[0] for row in db.execute(sql).fetchall()],
            ["missing"],
        )

    def test_settlement_link_mismatch_detects_deleted_and_wrong_amount(self):
        sql = audit_queries()["ledger_settlement_transaction_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, currency_code TEXT, direction TEXT);
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, is_reversed INTEGER, transaction_id TEXT,
              amount_minor INTEGER, account_id TEXT
            );
            CREATE TABLE money_transactions(
              id TEXT, is_deleted INTEGER, amount_minor INTEGER, account_id TEXT,
              currency_code TEXT, kind TEXT
            );
            INSERT INTO ledger_entries VALUES ('e','INR','receivable');
            INSERT INTO ledger_settlements VALUES
              ('good','e',0,'t1',50,'a'),
              ('deleted','e',0,'t2',30,'a'),
              ('wrong','e',0,'t3',20,'a'),
              ('reversed','e',1,'t4',99,'a');
            INSERT INTO money_transactions VALUES
              ('t1',0,50,'a','INR','income'),
              ('t2',1,30,'a','INR','income'),
              ('t3',0,21,'a','INR','income'),
              ('t4',0,99,'a','INR','income');
        """)
        found = {row[0] for row in db.execute(sql).fetchall()}
        self.assertEqual(found, {"deleted", "wrong"})

    def test_duplicate_settlement_transaction_references_are_reported_for_each_row(self):
        sql = audit_queries()["ledger_settlement_duplicate_transaction_reference"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_settlements(id TEXT, transaction_id TEXT);
            INSERT INTO ledger_settlements VALUES
              ('s1','tx_shared'), ('s2','tx_shared'),
              ('s3','tx_unique'), ('s4',NULL);
        """)
        found = {row[0] for row in db.execute(sql).fetchall()}
        self.assertEqual(found, {"s1", "s2"})

    def test_duplicate_reference_audit_includes_reversed_rows_too(self):
        sql = audit_queries()["ledger_settlement_duplicate_transaction_reference"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_settlements(
              id TEXT, transaction_id TEXT, is_reversed INTEGER
            );
            INSERT INTO ledger_settlements VALUES
              ('active','tx1',0), ('reversed','tx1',1);
        """)
        found = {row[0] for row in db.execute(sql).fetchall()}
        self.assertEqual(found, {"active", "reversed"})

    def test_reversed_settlement_original_transaction_audit_checks_full_link(self):
        sql = audit_queries()["ledger_reversed_settlement_original_transaction_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, direction TEXT, currency_code TEXT);
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, is_reversed INTEGER, transaction_id TEXT,
              amount_minor INTEGER, account_id TEXT
            );
            CREATE TABLE money_transactions(
              id TEXT, is_deleted INTEGER, amount_minor INTEGER, account_id TEXT,
              currency_code TEXT, kind TEXT
            );
            INSERT INTO ledger_entries VALUES
              ('recv','receivable','INR'), ('pay','payable','USD');
            INSERT INTO ledger_settlements VALUES
              ('good_recv','recv',1,'t1',500,'a'),
              ('good_pay','pay',1,'t2',600,'b'),
              ('missing_link','recv',1,NULL,100,'a'),
              ('missing_tx','recv',1,'absent',110,'a'),
              ('deleted_tx','recv',1,'t3',120,'a'),
              ('wrong_amount','recv',1,'t4',130,'a'),
              ('wrong_account','recv',1,'t5',140,'a'),
              ('wrong_currency','recv',1,'t6',150,'a'),
              ('wrong_kind','pay',1,'t7',160,'b');
            INSERT INTO money_transactions VALUES
              ('t1',0,500,'a','INR','income'),
              ('t2',0,600,'b','USD','expense'),
              ('t3',1,120,'a','INR','income'),
              ('t4',0,131,'a','INR','income'),
              ('t5',0,140,'other','INR','income'),
              ('t6',0,150,'a','EUR','income'),
              ('t7',0,160,'b','USD','income');
        """)
        found = {row[0] for row in db.execute(sql).fetchall()}
        self.assertEqual(found, {
            "missing_link", "missing_tx", "deleted_tx", "wrong_amount",
            "wrong_account", "wrong_currency", "wrong_kind",
        })

    def test_reversal_audit_detects_missing_wrong_and_deleted_reversal_transactions(self):
        sql = audit_queries()["ledger_settlement_reversal_transaction_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, direction TEXT, currency_code TEXT);
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, amount_minor INTEGER, account_id TEXT,
              is_reversed INTEGER, reversed_at TEXT
            );
            CREATE TABLE money_transactions(
              id TEXT, reference_code TEXT, is_deleted INTEGER, amount_minor INTEGER,
              account_id TEXT, currency_code TEXT, kind TEXT,
              destination_account_id TEXT, category_id TEXT
            );
            INSERT INTO ledger_entries VALUES
              ('e1','receivable','INR'), ('e2','payable','USD');
            INSERT INTO ledger_settlements VALUES
              ('good','e1',500,'a',1,'2026-01-02'),
              ('missing','e1',400,'a',1,'2026-01-03'),
              ('deleted','e1',300,'a',1,'2026-01-04'),
              ('wrong','e2',200,'b',1,'2026-01-05'),
              ('active_has_reversal','e1',100,'a',0,NULL);
            INSERT INTO money_transactions VALUES
              ('r1','ledger-reversal:good',0,500,'a','INR','expense',NULL,NULL),
              ('r2','ledger-reversal:deleted',1,300,'a','INR','expense',NULL,NULL),
              ('r3','ledger-reversal:wrong',0,200,'b','USD','expense',NULL,NULL),
              ('r4','ledger-reversal:active_has_reversal',0,100,'a','INR','expense',NULL,NULL);
        """)
        found = {row[0] for row in db.execute(sql).fetchall()}
        self.assertEqual(found, {"missing", "deleted", "wrong", "active_has_reversal"})

    def test_reversal_audit_flags_duplicate_reversal_transactions(self):
        sql = audit_queries()["ledger_settlement_reversal_transaction_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, direction TEXT, currency_code TEXT);
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, amount_minor INTEGER, account_id TEXT,
              is_reversed INTEGER, reversed_at TEXT
            );
            CREATE TABLE money_transactions(
              id TEXT, reference_code TEXT, is_deleted INTEGER, amount_minor INTEGER,
              account_id TEXT, currency_code TEXT, kind TEXT,
              destination_account_id TEXT, category_id TEXT
            );
            INSERT INTO ledger_entries VALUES ('e','payable','INR');
            INSERT INTO ledger_settlements VALUES ('s','e',900,'a',1,'2026-01-02');
            INSERT INTO money_transactions VALUES
              ('r1','ledger-reversal:s',0,900,'a','INR','income',NULL,NULL),
              ('r2','ledger-reversal:s',0,900,'a','INR','income',NULL,NULL);
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"s"},
        )

    def test_reversal_transaction_cannot_be_reused_as_another_settlement_original(self):
        sql = audit_queries()["ledger_reversal_transaction_reused_by_settlement"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_settlements(id TEXT, transaction_id TEXT, is_reversed INTEGER);
            CREATE TABLE money_transactions(id TEXT, reference_code TEXT);
            INSERT INTO ledger_settlements VALUES
              ('reversed','original_tx',1), ('other','reversal_tx',0),
              ('unrelated','other_tx',0);
            INSERT INTO money_transactions VALUES
              ('reversal_tx','ledger-reversal:reversed'),
              ('other_reversal','ledger-reversal:unrelated');
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"reversed"},
        )

    def test_orphan_reversal_transactions_are_reported(self):
        sql = audit_queries()["orphan_ledger_reversal_transaction"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_settlements(id TEXT);
            CREATE TABLE money_transactions(id TEXT, reference_code TEXT);
            INSERT INTO ledger_settlements VALUES ('existing');
            INSERT INTO money_transactions VALUES
              ('valid','ledger-reversal:existing'),
              ('orphan','ledger-reversal:missing'),
              ('ordinary','manual-reference');
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"orphan"},
        )

    def test_transaction_reference_audit_flags_bad_active_records(self):
        sql = audit_queries()["transaction_reference_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE accounts(id TEXT, currency_code TEXT);
            CREATE TABLE categories(id TEXT, kind TEXT);
            CREATE TABLE money_transactions(
              id TEXT, is_deleted INTEGER, account_id TEXT,
              currency_code TEXT, kind TEXT, destination_account_id TEXT,
              category_id TEXT
            );
            INSERT INTO accounts VALUES ('a','INR'), ('b','USD');
            INSERT INTO categories VALUES ('expense_cat','expense');
            INSERT INTO money_transactions VALUES
              ('valid',0,'a','INR','expense',NULL,'expense_cat'),
              ('bad_currency',0,'a','USD','income',NULL,NULL),
              ('bad_transfer',0,'a','INR','transfer','a',NULL),
              ('bad_category',0,'a','INR','income',NULL,'expense_cat'),
              ('deleted_bad',1,'a','USD','income',NULL,NULL);
        """)
        found = {row[0] for row in db.execute(sql).fetchall()}
        self.assertEqual(found, {"bad_currency", "bad_transfer", "bad_category"})

    def test_budget_audit_flags_invalid_period_and_non_expense_category(self):
        sql = audit_queries()["budget_configuration_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE categories(id TEXT, kind TEXT);
            CREATE TABLE budgets(
              id TEXT, is_archived INTEGER, period_start TEXT, period_end TEXT,
              category_id TEXT, currency_code TEXT DEFAULT 'INR'
            );
            INSERT INTO categories VALUES ('income_cat','income'), ('expense_cat','expense');
            INSERT INTO budgets(id,is_archived,period_start,period_end,category_id) VALUES
              ('valid',0,'2026-01-01','2026-02-01','expense_cat'),
              ('bad_period',0,'2026-02-01','2026-01-01',NULL),
              ('bad_category',0,'2026-01-01','2026-02-01','income_cat'),
              ('archived_bad',1,'2026-02-01','2026-01-01',NULL);
        """)
        found = {row[0] for row in db.execute(sql).fetchall()}
        self.assertEqual(found, {"bad_period", "bad_category"})

    def test_dashboard_route_and_read_only_label_are_wired(self):
        router = (ROOT / "lib/app/router/app_router.dart").read_text()
        dashboard = (ROOT / "lib/features/dashboard/presentation/dashboard_screen.dart").read_text()
        screen = (ROOT / "lib/features/finance/presentation/financial_integrity_screen.dart").read_text()
        self.assertIn("path: '/integrity'", router)
        self.assertIn("_open('/integrity')", dashboard)
        self.assertIn("Read-only checks. No financial records were changed.", screen)
        self.assertIn("FinancialIntegrityAuditRepository(profileId, db).run()", screen)



    def test_settlement_account_currency_must_match_entry_currency(self):
        sql = audit_queries()["ledger_settlement_account_currency_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, currency_code TEXT);
            CREATE TABLE ledger_settlements(id TEXT, entry_id TEXT, account_id TEXT);
            CREATE TABLE accounts(id TEXT, currency_code TEXT);
            INSERT INTO ledger_entries VALUES ('inr_entry','INR'), ('usd_entry','USD');
            INSERT INTO accounts VALUES ('inr_account','INR'), ('usd_account','USD'), ('null_currency',NULL);
            INSERT INTO ledger_settlements VALUES
              ('valid_inr','inr_entry','inr_account'),
              ('valid_usd','usd_entry','usd_account'),
              ('wrong_currency','inr_entry','usd_account'),
              ('legacy_null','inr_entry',NULL),
              ('null_account_currency','inr_entry','null_currency');
        """)
        self.assertEqual({row[0] for row in db.execute(sql).fetchall()},
            {"null_account_currency", "wrong_currency"})

    def test_original_transaction_reference_must_identify_its_settlement(self):
        sql = audit_queries()["ledger_settlement_transaction_reference_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_settlements(id TEXT, transaction_id TEXT, is_reversed INTEGER);
            CREATE TABLE money_transactions(id TEXT, reference_code TEXT);
            INSERT INTO ledger_settlements VALUES
              ('good','tx_good',0), ('wrong_ref','tx_wrong',0),
              ('missing_link','absent',0), ('null_link','tx_null',0),
              ('reversed_wrong_ref','tx_reversed',1);
            INSERT INTO money_transactions VALUES
              ('tx_good','ledger:good'),
              ('tx_wrong','ledger:some_other_settlement'),
              ('tx_null',NULL), ('tx_reversed','ledger:not_reversed_wrong');
        """)
        self.assertEqual({row[0] for row in db.execute(sql).fetchall()},
                         {"wrong_ref", "missing_link", "null_link", "reversed_wrong_ref"})

    def test_original_transaction_reference_collision_is_reported(self):
        sql = audit_queries()["ledger_settlement_transaction_reference_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_settlements(id TEXT, transaction_id TEXT);
            CREATE TABLE money_transactions(id TEXT, reference_code TEXT);
            INSERT INTO ledger_settlements VALUES ('s1','tx1'), ('s2','tx2');
            INSERT INTO money_transactions VALUES ('tx1','ledger:s1'), ('tx2','ledger:s1');
        """)
        self.assertEqual({row[0] for row in db.execute(sql).fetchall()}, {"s2"})



    def test_ledger_entry_nonpositive_amount_is_reported(self):
        sql = audit_queries()["ledger_entry_amount_out_of_bounds"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, amount_minor INTEGER);
            INSERT INTO ledger_entries VALUES
              ('positive',100), ('zero',0), ('negative',-1), ('null_amount',NULL);
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"zero", "negative", "null_amount"},
        )

    def test_ledger_entry_direction_accepts_only_receivable_and_payable(self):
        sql = audit_queries()["ledger_entry_direction_invalid"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, direction TEXT);
            INSERT INTO ledger_entries VALUES
              ('receivable','receivable'), ('payable','payable'),
              ('income','income'), ('empty',''), ('null_direction',NULL);
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"income", "empty", "null_direction"},
        )

    def test_ledger_entry_currency_code_requires_three_uppercase_ascii_letters(self):
        sql = audit_queries()["ledger_entry_currency_code_invalid"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, currency_code TEXT);
            INSERT INTO ledger_entries VALUES
              ('inr','INR'), ('usd','USD'), ('lowercase','inr'),
              ('short','US'), ('long','USDT'), ('symbol','U$D'),
              ('empty',''), ('null_code',NULL);
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"lowercase", "short", "long", "symbol", "empty", "null_code"},
        )

    def test_ledger_entries_for_archived_parties_are_reported(self):
        sql = audit_queries()["ledger_entry_party_archived"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, party_id TEXT);
            CREATE TABLE ledger_parties(id TEXT, is_archived INTEGER);
            INSERT INTO ledger_parties VALUES ('active_party',0), ('archived_party',1);
            INSERT INTO ledger_entries VALUES
              ('valid','active_party'), ('archived_party_entry','archived_party');
        """)
        self.assertEqual(
            [row[0] for row in db.execute(sql).fetchall()],
            ["archived_party_entry"],
        )


    def test_party_settlement_aggregate_matches_active_history_per_currency_and_direction(self):
        sql = audit_queries()["ledger_party_settlement_aggregate_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(
              id TEXT, party_id TEXT, currency_code TEXT,
              direction TEXT, settled_minor INTEGER
            );
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, amount_minor INTEGER, is_reversed INTEGER
            );
            INSERT INTO ledger_entries VALUES
              ('a1','party_a','INR','receivable',60),
              ('a2','party_a','INR','receivable',40),
              ('b1','party_b','USD','payable',50),
              ('c1','party_c','INR','receivable',0),
              ('d1','party_d','INR','payable',0),
              ('e1','party_e','INR','receivable',10),
              ('e2','party_e','USD','receivable',5),
              ('f1','party_f','INR','receivable',10),
              ('f2','party_f','INR','payable',5);
            INSERT INTO ledger_settlements VALUES
              ('a_s1','a1',25,0), ('a_s2','a1',35,0),
              ('a_reversed','a1',900,1), ('a_s3','a2',40,0),
              ('b_s1','b1',20,0), ('b_s2','b1',20,0),
              ('d_s1','d1',15,0),
              ('e_inr','e1',10,0), ('e_usd','e2',7,0),
              ('f_recv','f1',10,0), ('f_pay','f2',5,0);
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"party_b", "party_d", "party_e"},
        )

    def test_party_settlement_aggregate_ignores_reversed_rows(self):
        sql = audit_queries()["ledger_party_settlement_aggregate_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(
              id TEXT, party_id TEXT, currency_code TEXT,
              direction TEXT, settled_minor INTEGER
            );
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, amount_minor INTEGER, is_reversed INTEGER
            );
            INSERT INTO ledger_entries VALUES ('e','p','INR','receivable',10);
            INSERT INTO ledger_settlements VALUES
              ('active','e',10,0), ('reversed','e',500,1);
        """)
        self.assertEqual(db.execute(sql).fetchall(), [])


    def test_party_aggregate_overpayment_is_checked_per_currency_and_direction(self):
        sql = audit_queries()["ledger_party_settlement_aggregate_overpayment"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(
              id TEXT, party_id TEXT, currency_code TEXT,
              direction TEXT, amount_minor INTEGER
            );
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, amount_minor INTEGER, is_reversed INTEGER
            );
            INSERT INTO ledger_entries VALUES
              ('valid','p1','INR','receivable',100),
              ('over','p2','INR','receivable',100),
              ('split_inr','p3','INR','receivable',100),
              ('split_usd','p3','USD','receivable',100),
              ('split_payable','p4','INR','payable',100);
            INSERT INTO ledger_settlements VALUES
              ('valid_s','valid',100,0),
              ('over_s1','over',70,0), ('over_s2','over',50,0),
              ('split_inr_s','split_inr',100,0),
              ('split_usd_s','split_usd',120,0),
              ('split_pay_s','split_payable',100,0),
              ('reversed_extra','valid',900,1);
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"p2", "p3"},
        )


    def test_orphan_ledger_settlement_transactions_are_reported_without_false_positives(self):
        sql = audit_queries()["orphan_ledger_settlement_transaction"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_settlements(id TEXT, transaction_id TEXT);
            CREATE TABLE money_transactions(id TEXT, reference_code TEXT);
            INSERT INTO ledger_settlements VALUES
              ('settlement_ok','tx_ok'),
              ('settlement_other','tx_other');
            INSERT INTO money_transactions VALUES
              ('tx_ok','ledger:settlement_ok'),
              ('tx_other','ledger:settlement_wrong'),
              ('orphan','ledger:deleted_settlement'),
              ('ordinary','manual:reference'),
              ('empty_ref','');
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"tx_other", "orphan"},
        )


    def test_end_to_end_ledger_settlement_lifecycle_reconciles_across_audits(self):
        queries = audit_queries()
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_parties(id TEXT PRIMARY KEY);
            CREATE TABLE accounts(id TEXT PRIMARY KEY, currency_code TEXT);
            CREATE TABLE ledger_entries(
              id TEXT PRIMARY KEY, party_id TEXT, currency_code TEXT,
              direction TEXT, amount_minor INTEGER, settled_minor INTEGER
            );
            CREATE TABLE ledger_settlements(
              id TEXT PRIMARY KEY, entry_id TEXT, amount_minor INTEGER,
              account_id TEXT, transaction_id TEXT, is_reversed INTEGER,
              occurred_at TEXT, reversed_at TEXT
            );
            CREATE TABLE money_transactions(
              id TEXT PRIMARY KEY, reference_code TEXT, is_deleted INTEGER,
              amount_minor INTEGER, account_id TEXT, currency_code TEXT,
              kind TEXT, occurred_at TEXT, destination_account_id TEXT,
              category_id TEXT
            );
            INSERT INTO ledger_parties VALUES ('party-1');
            INSERT INTO accounts VALUES ('cash-1','INR');
            INSERT INTO ledger_entries VALUES
              ('entry-1','party-1','INR','receivable',1000,0);
        """)

        checks = (
            "ledger_party_settlement_aggregate_mismatch",
            "ledger_party_settlement_aggregate_overpayment",
            "ledger_settlement_account_balance_impact_mismatch",
            "ledger_settlement_transaction_mismatch",
            "ledger_reversed_settlement_original_transaction_mismatch",
            "ledger_settlement_reversal_transaction_mismatch",
            "ledger_settlement_lifecycle_timestamp_mismatch",
            "orphan_ledger_settlement_transaction",
            "orphan_ledger_reversal_transaction",
            "ledger_settlement_duplicate_transaction_reference",
        )

        def findings():
            return {
                code: [row[0] for row in db.execute(queries[code]).fetchall()]
                for code in checks
            }

        # Create a partial settlement and its matching finance transaction.
        db.execute("""INSERT INTO money_transactions VALUES
          ('tx-1','ledger:settlement-1',0,400,'cash-1','INR','income',
           '2026-01-01T10:00:00Z',NULL,NULL)""")
        db.execute("""INSERT INTO ledger_settlements VALUES
          ('settlement-1','entry-1',400,'cash-1','tx-1',0,
           '2026-01-01T10:00:00Z',NULL)""")
        db.execute("UPDATE ledger_entries SET settled_minor=400 WHERE id='entry-1'")
        self.assertTrue(all(not rows for rows in findings().values()))

        # Edit the settlement, original transaction and stored aggregate together.
        db.execute("UPDATE money_transactions SET amount_minor=500 WHERE id='tx-1'")
        db.execute("UPDATE ledger_settlements SET amount_minor=500 WHERE id='settlement-1'")
        db.execute("UPDATE ledger_entries SET settled_minor=500 WHERE id='entry-1'")
        self.assertTrue(all(not rows for rows in findings().values()))

        # Reverse it with an equal-and-opposite, timestamp-linked transaction.
        db.execute("""UPDATE ledger_settlements SET is_reversed=1,
          reversed_at='2026-01-02T11:00:00Z' WHERE id='settlement-1'""")
        db.execute("""INSERT INTO money_transactions VALUES
          ('reverse-1','ledger-reversal:settlement-1',0,500,'cash-1','INR',
           'expense','2026-01-02T11:00:00Z',NULL,NULL)""")
        db.execute("UPDATE ledger_entries SET settled_minor=0 WHERE id='entry-1'")
        self.assertTrue(all(not rows for rows in findings().values()))

        # Deliberately corrupt the reversal amount: both lifecycle and account
        # movement checks must identify the same affected settlement/account.
        db.execute("UPDATE money_transactions SET amount_minor=499 WHERE id='reverse-1'")
        result = findings()
        self.assertEqual(result["ledger_settlement_reversal_transaction_mismatch"],
                         ["settlement-1"])
        self.assertEqual(result["ledger_settlement_account_balance_impact_mismatch"],
                         ["cash-1"])

        # Restore the value and introduce a stale ledger aggregate; the party
        # reconciliation check must detect it independently.
        db.execute("UPDATE money_transactions SET amount_minor=500 WHERE id='reverse-1'")
        db.execute("UPDATE ledger_entries SET settled_minor=1 WHERE id='entry-1'")
        result = findings()
        self.assertEqual(result["ledger_party_settlement_aggregate_mismatch"],
                         ["party-1"])
        db.close()



if __name__ == "__main__":
    unittest.main()


    def test_settlement_lifecycle_timestamps_match_original_and_reversal(self):
        sql = audit_queries()["ledger_settlement_lifecycle_timestamp_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_settlements(
              id TEXT, transaction_id TEXT, occurred_at TEXT,
              is_reversed INTEGER, reversed_at TEXT
            );
            CREATE TABLE money_transactions(
              id TEXT, reference_code TEXT, occurred_at TEXT
            );
            INSERT INTO ledger_settlements VALUES
              ('active_ok','tx1','2026-01-01T10:00:00Z',0,NULL),
              ('active_bad_time','tx2','2026-01-01T10:00:00Z',0,NULL),
              ('reversed_ok','tx3','2026-01-02T10:00:00Z',1,'2026-01-03T10:00:00Z'),
              ('reversed_bad_original','tx4','2026-01-02T10:00:00Z',1,'2026-01-03T10:00:00Z'),
              ('reversed_bad_reverse','tx5','2026-01-02T10:00:00Z',1,'2026-01-03T10:00:00Z');
            INSERT INTO money_transactions VALUES
              ('tx1','ledger:active_ok','2026-01-01T10:00:00Z'),
              ('tx2','ledger:active_bad_time','2026-01-01T10:01:00Z'),
              ('tx3','ledger:reversed_ok','2026-01-02T10:00:00Z'),
              ('rev3','ledger-reversal:reversed_ok','2026-01-03T10:00:00Z'),
              ('tx4','ledger:reversed_bad_original','2026-01-02T10:01:00Z'),
              ('rev4','ledger-reversal:reversed_bad_original','2026-01-03T10:00:00Z'),
              ('tx5','ledger:reversed_bad_reverse','2026-01-02T10:00:00Z'),
              ('rev5','ledger-reversal:reversed_bad_reverse','2026-01-03T10:01:00Z');
        """)
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()},
            {"active_bad_time", "reversed_bad_original", "reversed_bad_reverse"},
        )

    def test_settlement_account_balance_impact_reconciles_active_and_reversed(self):
        sql = audit_queries()["ledger_settlement_account_balance_impact_mismatch"]
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE ledger_entries(id TEXT, direction TEXT, currency_code TEXT);
            CREATE TABLE ledger_settlements(
              id TEXT, entry_id TEXT, account_id TEXT, amount_minor INTEGER,
              is_reversed INTEGER, transaction_id TEXT
            );
            CREATE TABLE money_transactions(
              id TEXT, reference_code TEXT, account_id TEXT, currency_code TEXT,
              amount_minor INTEGER, kind TEXT, is_deleted INTEGER
            );
            INSERT INTO ledger_entries VALUES
              ('recv','receivable','INR'), ('pay','payable','INR');
            INSERT INTO ledger_settlements VALUES
              ('active','recv','cash',100,0,'tx_active'),
              ('reversed','pay','cash',40,1,'tx_reversed');
            INSERT INTO money_transactions VALUES
              ('tx_active','ledger:active','cash','INR',100,'income',0),
              ('tx_reversed','ledger:reversed','cash','INR',40,'expense',0),
              ('tx_reverse','ledger-reversal:reversed','cash','INR',40,'income',0);
        """)
        self.assertEqual(db.execute(sql).fetchall(), [])
        db.execute("UPDATE money_transactions SET amount_minor=39 WHERE id='tx_reverse'")
        self.assertEqual(
            [row[0] for row in db.execute(sql).fetchall()], ["cash"]
        )
        db.execute("UPDATE money_transactions SET amount_minor=40 WHERE id='tx_reverse'")
        db.execute("UPDATE money_transactions SET account_id='savings' WHERE id='tx_active'")
        self.assertEqual(
            {row[0] for row in db.execute(sql).fetchall()}, {"cash", "savings"}
        )

