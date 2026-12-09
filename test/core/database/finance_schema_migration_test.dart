import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/finance_schema.dart';

class _RecordingDatabase {
  final List<String> statements = [];
  final List<MapEntry<String, Map<String, Object?>>> inserts = [];
  final List<MapEntry<String, Map<String, Object?>>> updates = [];

  Future<void> execute(String sql) async {
    statements.add(sql);
  }

  Future<int> insert(String table, Map<String, Object?> values) async {
    inserts.add(MapEntry(table, Map<String, Object?>.from(values)));
    return 1;
  }

  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) async {
    updates.add(MapEntry(table, Map<String, Object?>.from(values)));
    return 1;
  }

  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    int? limit,
  }) async {
    if (table != 'categories') return [];
    final rows = inserts
        .where((entry) => entry.key == 'categories')
        .map((entry) => entry.value)
        .where((row) => where == null || row['id'] == whereArgs?.first)
        .map((row) => Map<String, Object?>.from(row))
        .toList();
    return limit == null ? rows : rows.take(limit).toList();
  }
}

void main() {
  group('Finance schema fresh database creation', () {
    test('creates profile metadata, finance tables, default categories, and stable history index',
        () async {
      final database = _RecordingDatabase();

      await FinanceSchema.create(database, 'profile_personal');

      expect(database.statements.first, contains('PRAGMA foreign_keys = ON'));
      expect(
        database.statements.any(
          (sql) => sql.contains('CREATE TABLE money_transactions'),
        ),
        isTrue,
      );
      expect(
        database.statements.any(
          (sql) => sql.contains('CREATE TABLE accounts'),
        ),
        isTrue,
      );
      expect(
        database.statements.any(
          (sql) => sql.contains('CREATE TABLE categories'),
        ),
        isTrue,
      );
      expect(
        database.statements.any(
          (sql) => sql.contains('CREATE TABLE recurring_rules'),
        ),
        isTrue,
      );
      expect(
        database.statements.any(
          (sql) =>
              sql.contains('CREATE INDEX idx_txn_history_stable_order') &&
              sql.contains('occurred_at DESC, created_at DESC, id DESC'),
        ),
        isTrue,
      );
      expect(
        database.inserts.where((row) => row.key == 'categories'),
        hasLength(30),
      );
      expect(database.inserts.first.key, 'mmm_profile_metadata');
      expect(database.inserts.first.value, {
        'profile_id': 'profile_personal',
        'schema_version': FinanceSchema.version,
      });
      expect(database.inserts.first.key, 'mmm_profile_metadata');
      final preferences = database.inserts.singleWhere(
        (row) => row.key == 'notification_preferences',
      );
      expect(preferences.value['enabled'], 0);
      expect(preferences.value['daily_summary_enabled'], 0);
      final seeded = database.inserts
          .where((row) => row.key == 'categories')
          .map((row) => row.value)
          .toList();
      expect(seeded.where((row) => row['parent_id'] == null), hasLength(15));
      expect(seeded.where((row) => row['parent_id'] != null), hasLength(15));
      expect(seeded.every((row) => row['is_system'] == 1), isTrue);
    });
  });

  group('Finance schema transaction history index', () {
    late String schemaSource;
    late String repositorySource;

    setUpAll(() {
      schemaSource =
          File('lib/core/database/finance_schema.dart').readAsStringSync();
      repositorySource =
          File('lib/features/finance/data/finance_repositories.dart')
              .readAsStringSync();
    });

    test('schema version matches the current v19 schema', () {
      expect(
        RegExp(r'static const version\s*=\s*19\s*;').hasMatch(schemaSource),
        isTrue,
      );
    });

    test('v14 and v15 retain account suffix and add budget currency', () {
      expect(schemaSource, contains('account_last4 TEXT'));
      expect(schemaSource,
          contains('ALTER TABLE accounts ADD COLUMN account_last4 TEXT'));
      expect(schemaSource, contains('idx_accounts_last4_active'));
      expect(
          schemaSource, contains("currency_code TEXT NOT NULL DEFAULT 'INR'"));
    });

    test(
        'upgrade from v14 adds INR-defaulted budget currency without rebuilding budgets',
        () async {
      final database = _RecordingDatabase();

      await FinanceSchema.migrate(database, 14, 15);

      expect(
        database.statements.any(
          (sql) => sql.contains(
            'ALTER TABLE budgets ADD COLUMN currency_code TEXT NOT NULL DEFAULT',
          ),
        ),
        isTrue,
      );
      expect(database.updates.single.value, {'schema_version': 15});
    });

    test('repository ordering matches the stable composite index', () {
      expect(
        repositorySource,
        contains('orderBy: \'occurred_at DESC, created_at DESC, id DESC\''),
      );
      expect(
        schemaSource,
        contains(
          'ON money_transactions(occurred_at DESC, created_at DESC, id DESC)',
        ),
      );
    });

    test('upgrade from version 5 executes historical index migrations',
        () async {
      final database = _RecordingDatabase();

      await FinanceSchema.migrate(database, 5, 12);

      expect(
        database.statements.any(
          (sql) =>
              sql.contains('CREATE INDEX IF NOT EXISTS idx_txn_history_order'),
        ),
        isTrue,
      );
      expect(
        database.statements.any(
          (sql) => sql.contains('DROP INDEX IF EXISTS idx_txn_history_order'),
        ),
        isTrue,
      );
      expect(
        database.statements.any(
          (sql) => sql.contains(
              'CREATE INDEX IF NOT EXISTS idx_txn_history_stable_order'),
        ),
        isTrue,
      );
      expect(database.updates.single.key, 'mmm_profile_metadata');
      expect(database.updates.single.value, {'schema_version': 12});
    });

    test('upgrade from version 6 creates the stable index and later migrations',
        () async {
      final database = _RecordingDatabase();

      await FinanceSchema.migrate(database, 6, 12);

      expect(
        database.statements.first,
        contains('DROP INDEX IF EXISTS idx_txn_history_order'),
      );
      expect(
        database.statements.any(
          (sql) => sql.contains(
              'CREATE INDEX IF NOT EXISTS idx_txn_history_stable_order'),
        ),
        isTrue,
      );
      expect(
        database.statements.any(
          (sql) => sql.contains('CREATE TABLE notification_operation_log_v10'),
        ),
        isTrue,
      );
      expect(database.updates.single.value, {'schema_version': 12});
    });

    test(
        'upgrade from version 9 rebuilds notification history for verify events',
        () async {
      final database = _RecordingDatabase();

      await FinanceSchema.migrate(database, 9, 10);

      expect(database.statements, hasLength(4));
      expect(
        database.statements[0],
        contains('CREATE TABLE notification_operation_log_v10'),
      );
      expect(
        database.statements[1],
        contains('INSERT INTO notification_operation_log_v10'),
      );
      expect(database.statements[2],
          contains('DROP TABLE notification_operation_log'));
      expect(
        database.statements[3],
        contains(
            'ALTER TABLE notification_operation_log_v10 RENAME TO notification_operation_log'),
      );
      expect(database.updates.single.value, {'schema_version': 10});
    });

    test('upgrade from version 11 links settlements to finance accounts',
        () async {
      final database = _RecordingDatabase();

      await FinanceSchema.migrate(database, 11, 12);

      expect(
        database.statements.any(
          (sql) => sql.contains(
              'ALTER TABLE ledger_settlements ADD COLUMN account_id TEXT REFERENCES accounts(id)'),
        ),
        isTrue,
      );
      expect(
        database.statements.any(
          (sql) => sql.contains(
              'CREATE INDEX IF NOT EXISTS idx_ledger_settlements_account'),
        ),
        isTrue,
      );
      expect(
        database.statements.any(
          (sql) => sql.contains(
              'ALTER TABLE ledger_settlements ADD COLUMN transaction_id TEXT REFERENCES money_transactions(id)'),
        ),
        isTrue,
      );
      expect(database.updates.single.value, {'schema_version': 12});
    });

    test('upgrade from version 13 adds optional bank account suffix metadata',
        () async {
      final database = _RecordingDatabase();

      await FinanceSchema.migrate(database, 13, 14);

      expect(
        database.statements.any(
          (sql) => sql
              .contains('ALTER TABLE accounts ADD COLUMN account_last4 TEXT'),
        ),
        isTrue,
      );
      expect(
        database.statements.any(
          (sql) => sql.contains('idx_accounts_last4_active'),
        ),
        isTrue,
      );
      expect(database.updates.single.value, {'schema_version': 14});
    });

    test('upgrade from v15 creates durable budget notification state',
        () async {
      final database = _RecordingDatabase();

      await FinanceSchema.migrate(database, 15, 16);

      expect(
        database.statements.single,
        contains('CREATE TABLE IF NOT EXISTS budget_notification_state'),
      );
      expect(
        database.statements.single,
        contains('UNIQUE(budget_id, period_start, threshold_percent)'),
      );
      expect(database.updates.single.value, {'schema_version': 16});
    });

    test('upgrade from v16 adds configurable budget thresholds', () async {
      final database = _RecordingDatabase();

      await FinanceSchema.migrate(database, 16, 17);

      expect(database.statements, hasLength(2));
      expect(
        database.statements[0],
        contains('budget_warning_percent INTEGER NOT NULL DEFAULT 80'),
      );
      expect(
        database.statements[1],
        contains('budget_limit_percent INTEGER NOT NULL DEFAULT 100'),
      );
      expect(database.updates.single.value, {'schema_version': 17});
    });

    test('upgrade from v17 widens budget notification thresholds to 1..100',
        () async {
      final database = _RecordingDatabase();

      await FinanceSchema.migrate(database, 17, 18);

      expect(database.statements, hasLength(4));
      expect(
        database.statements[0],
        contains('CREATE TABLE budget_notification_state_v18'),
      );
      expect(
        database.statements[0],
        contains(
            'threshold_percent INTEGER NOT NULL CHECK(threshold_percent BETWEEN 1 AND 100)'),
      );
      expect(
        database.statements[1],
        contains(
            'SELECT id, budget_id, period_start, threshold_percent, scheduled_at'),
      );
      expect(database.statements[2], 'DROP TABLE budget_notification_state');
      expect(
        database.statements[3],
        'ALTER TABLE budget_notification_state_v18 RENAME TO budget_notification_state',
      );
      expect(database.updates.single.value, {'schema_version': 18});
    });

    test('upgrade from v18 seeds built-in categories without touching other rows', () async {
      final database = _RecordingDatabase();
      await FinanceSchema.migrate(database, 18, 19);
      final seeded = database.inserts.where((row) => row.key == 'categories');
      expect(seeded, hasLength(30));
      expect(seeded.any((row) => row.value['id'] == 'sys_exp_food'), isTrue);
      expect(seeded.any((row) => row.value['id'] == 'sys_inc_salary'), isTrue);
      expect(database.updates.single.value, {'schema_version': 19});
    });

    test('default category seeding is idempotent and preserves existing edits', () async {
      final database = _RecordingDatabase();
      await FinanceSchema.seedDefaultCategories(database);
      final countAfterFirstSeed =
          database.inserts.where((row) => row.key == 'categories').length;
      final food = database.inserts.firstWhere(
        (row) => row.key == 'categories' && row.value['id'] == 'sys_exp_food',
      );
      food.value['name'] = 'My renamed Food category';
      food.value['is_archived'] = 1;

      await FinanceSchema.seedDefaultCategories(database);

      expect(
        database.inserts.where((row) => row.key == 'categories'),
        hasLength(countAfterFirstSeed),
      );
      expect(food.value['name'], 'My renamed Food category');
      expect(food.value['is_archived'], 1);
    });

    test('current version does not rerun migrations', () async {
      final database = _RecordingDatabase();

      await FinanceSchema.migrate(database, 19, 19);

      expect(database.statements, isEmpty);
      expect(database.updates, isEmpty);
    });
  });
}
