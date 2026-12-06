import sqlite3
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCHEMA = ROOT / "lib/core/database/finance_schema.dart"


def dart_sql_block(source, marker):
    start = source.index(marker)
    open_quote = source.index("'''", start) + 3
    close_quote = source.index("'''", open_quote)
    return source[open_quote:close_quote].strip()


class SchemaV10SqliteMigrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = SCHEMA.read_text(encoding="utf-8")
        cls.block = cls.source.split(
            "if (oldVersion < 10 && newVersion >= 10)", 1
        )[1].split("if (newVersion > oldVersion)", 1)[0]

    def test_v9_rows_and_primary_keys_survive_v10_table_rebuild(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("""
            CREATE TABLE notification_operation_log (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              operation TEXT NOT NULL
                CHECK(operation IN ('reconcile','schedule','cancel')),
              outcome TEXT NOT NULL
                CHECK(outcome IN ('started','success','failed','denied')),
              occurred_at TEXT NOT NULL,
              item_count INTEGER NOT NULL DEFAULT 0 CHECK(item_count >= 0)
            )
        """)
        rows = [
            (4, "reconcile", "started", "2026-12-01T08:00:00Z", 0),
            (9, "schedule", "success", "2026-12-01T08:01:00Z", 3),
            (15, "cancel", "failed", "2026-12-01T08:02:00Z", 1),
        ]
        db.executemany(
            "INSERT INTO notification_operation_log "
            "(id, operation, outcome, occurred_at, item_count) VALUES (?,?,?,?,?)",
            rows,
        )

        create_sql = dart_sql_block(
            self.source, "await database.execute('''\n        CREATE TABLE notification_operation_log_v10"
        )
        insert_sql = dart_sql_block(
            self.source, "await database.execute('''\n        INSERT INTO notification_operation_log_v10"
        )
        db.execute(create_sql)
        db.execute(insert_sql)
        db.execute("DROP TABLE notification_operation_log")
        db.execute(
            "ALTER TABLE notification_operation_log_v10 "
            "RENAME TO notification_operation_log"
        )

        copied = db.execute(
            "SELECT id, operation, outcome, occurred_at, item_count "
            "FROM notification_operation_log ORDER BY id"
        ).fetchall()
        self.assertEqual(copied, rows)

        db.execute(
            "INSERT INTO notification_operation_log "
            "(operation, outcome, occurred_at, item_count) "
            "VALUES ('verify','success','2026-12-01T08:03:00Z',3)"
        )
        self.assertEqual(
            db.execute("SELECT id FROM notification_operation_log ORDER BY id DESC LIMIT 1").fetchone()[0],
            16,
        )
        db.close()

    def test_failed_copy_rolls_back_without_losing_v9_history(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("BEGIN")
        db.execute("""
            CREATE TABLE notification_operation_log (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              operation TEXT NOT NULL
                CHECK(operation IN ('reconcile','schedule','cancel')),
              outcome TEXT NOT NULL
                CHECK(outcome IN ('started','success','failed','denied')),
              occurred_at TEXT NOT NULL
            )
        """)
        db.execute(
            "INSERT INTO notification_operation_log "
            "(id,operation,outcome,occurred_at) VALUES "
            "(27,'schedule','success','2026-12-01T09:00:00Z')"
        )
        db.commit()

        create_sql = dart_sql_block(
            self.source, "await database.execute('''\n        CREATE TABLE notification_operation_log_v10"
        )
        insert_sql = dart_sql_block(
            self.source, "await database.execute('''\n        INSERT INTO notification_operation_log_v10"
        )
        db.execute("BEGIN")
        db.execute(create_sql)
        with self.assertRaises(sqlite3.OperationalError):
            db.execute(insert_sql)
        db.rollback()

        self.assertEqual(
            db.execute(
                "SELECT id,operation,outcome,occurred_at "
                "FROM notification_operation_log"
            ).fetchall(),
            [(27, "schedule", "success", "2026-12-01T09:00:00Z")],
        )
        tables = {
            row[0] for row in db.execute(
                "SELECT name FROM sqlite_master WHERE type='table'"
            )
        }
        self.assertIn("notification_operation_log", tables)
        self.assertNotIn("notification_operation_log_v10", tables)
        db.close()

    def test_failure_after_drop_before_rename_rolls_back_original_table(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("""
            CREATE TABLE notification_operation_log (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              operation TEXT NOT NULL
                CHECK(operation IN ('reconcile','schedule','cancel')),
              outcome TEXT NOT NULL
                CHECK(outcome IN ('started','success','failed','denied')),
              occurred_at TEXT NOT NULL,
              item_count INTEGER NOT NULL DEFAULT 0 CHECK(item_count >= 0)
            )
        """)
        db.execute(
            "INSERT INTO notification_operation_log "
            "(id,operation,outcome,occurred_at,item_count) VALUES "
            "(31,'cancel','failed','2026-12-01T09:01:00Z',2)"
        )
        db.commit()
        create_sql = dart_sql_block(
            self.source, "await database.execute('''\n        CREATE TABLE notification_operation_log_v10"
        )
        insert_sql = dart_sql_block(
            self.source, "await database.execute('''\n        INSERT INTO notification_operation_log_v10"
        )

        db.execute("BEGIN")
        db.execute(create_sql)
        db.execute(insert_sql)
        db.execute("DROP TABLE notification_operation_log")
        with self.assertRaises(sqlite3.OperationalError):
            db.execute("ALTER TABLE missing_temp_table RENAME TO notification_operation_log")
        db.rollback()

        self.assertEqual(
            db.execute(
                "SELECT id,operation,outcome,occurred_at,item_count "
                "FROM notification_operation_log"
            ).fetchall(),
            [(31, "cancel", "failed", "2026-12-01T09:01:00Z", 2)],
        )
        tables = {
            row[0] for row in db.execute(
                "SELECT name FROM sqlite_master WHERE type='table'"
            )
        }
        self.assertIn("notification_operation_log", tables)
        self.assertNotIn("notification_operation_log_v10", tables)
        db.close()

    def test_v10_check_constraint_accepts_verify_and_rejects_unknown_operations(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        create_sql = dart_sql_block(
            self.source, "await database.execute('''\n        CREATE TABLE notification_operation_log_v10"
        )
        db.execute(create_sql)
        db.execute(
            "INSERT INTO notification_operation_log_v10 "
            "(operation,outcome,occurred_at,item_count) VALUES "
            "('verify','success','2026-12-01T08:00:00Z',2)"
        )
        with self.assertRaises(sqlite3.IntegrityError):
            db.execute(
                "INSERT INTO notification_operation_log_v10 "
                "(operation,outcome,occurred_at,item_count) VALUES "
                "('unknown','success','2026-12-01T08:00:00Z',2)"
            )
        with self.assertRaises(sqlite3.IntegrityError):
            db.execute(
                "INSERT INTO notification_operation_log_v10 "
                "(operation,outcome,occurred_at,item_count) VALUES "
                "('verify','unknown','2026-12-01T08:00:00Z',2)"
            )
        db.close()

    def test_migration_is_narrow_and_copies_all_persisted_columns(self):
        self.assertIn("DROP TABLE notification_operation_log", self.block)
        self.assertIn(
            "ALTER TABLE notification_operation_log_v10 RENAME TO notification_operation_log",
            self.block,
        )
        self.assertIn(
            "SELECT id, operation, outcome, occurred_at, item_count",
            self.block,
        )
        self.assertNotIn("DROP TABLE accounts", self.block)
        self.assertNotIn("DROP TABLE money_transactions", self.block)

    def test_current_schema_version_is_eighteen_and_v10_migration_remains(self):
        self.assertRegex(self.source, r"static const version = 18;")
        self.assertIn("oldVersion < 10 && newVersion >= 10", self.source)


if __name__ == "__main__":
    unittest.main()
