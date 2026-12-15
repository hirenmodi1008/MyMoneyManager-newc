/// Versioned, per-profile finance schema. Every profile gets its own copy.
class FinanceSchema {
  FinanceSchema._();

  static const version = 19;

  static Future<void> create(
    dynamic database,
    String profileId,
  ) async {
    await database.execute('PRAGMA foreign_keys = ON');
    await database.execute('''
      CREATE TABLE mmm_profile_metadata (
        profile_id TEXT PRIMARY KEY NOT NULL,
        schema_version INTEGER NOT NULL
      )
    ''');
    await database.insert('mmm_profile_metadata', {
      'profile_id': profileId,
      'schema_version': version,
    });

    await database.execute('''
      CREATE TABLE accounts (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        account_type TEXT NOT NULL CHECK(account_type IN ('bank','cash','savings','credit','other')),
        account_last4 TEXT,
        currency_code TEXT NOT NULL DEFAULT 'INR',
        opening_balance_minor INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK(is_archived IN (0,1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await database.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        kind TEXT NOT NULL CHECK(kind IN ('income','expense')),
        parent_id TEXT,
        icon_code_point INTEGER,
        color_argb INTEGER,
        is_system INTEGER NOT NULL DEFAULT 0 CHECK(is_system IN (0,1)),
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK(is_archived IN (0,1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY(parent_id) REFERENCES categories(id) ON DELETE RESTRICT
      )
    ''');
    await database.execute('''
      CREATE TABLE money_transactions (
        id TEXT PRIMARY KEY NOT NULL,
        kind TEXT NOT NULL CHECK(kind IN ('income','expense','transfer')),
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        currency_code TEXT NOT NULL DEFAULT 'INR',
        occurred_at TEXT NOT NULL,
        note TEXT,
        category_id TEXT,
        account_id TEXT,
        destination_account_id TEXT,
        counterparty_name TEXT,
        reference_code TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0 CHECK(is_deleted IN (0,1)),
        FOREIGN KEY(category_id) REFERENCES categories(id) ON DELETE RESTRICT,
        FOREIGN KEY(account_id) REFERENCES accounts(id) ON DELETE RESTRICT,
        FOREIGN KEY(destination_account_id) REFERENCES accounts(id) ON DELETE RESTRICT,
        CHECK(
          (kind = 'income' AND account_id IS NOT NULL AND destination_account_id IS NULL) OR
          (kind = 'expense' AND account_id IS NOT NULL AND destination_account_id IS NULL) OR
          (kind = 'transfer' AND account_id IS NOT NULL AND destination_account_id IS NOT NULL AND account_id <> destination_account_id)
        )
      )
    ''');
    await database.execute('''
      CREATE TABLE budgets (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        period_type TEXT NOT NULL CHECK(period_type IN ('weekly','monthly','yearly')),
        period_start TEXT NOT NULL,
        period_end TEXT NOT NULL,
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        currency_code TEXT NOT NULL DEFAULT 'INR' CHECK(length(currency_code) = 3 AND currency_code NOT GLOB '*[^A-Z]*'),
        category_id TEXT,
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK(is_archived IN (0,1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY(category_id) REFERENCES categories(id) ON DELETE RESTRICT
      )
    ''');
    await database.execute('''
      CREATE TABLE ledger_parties (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        party_type TEXT NOT NULL CHECK(party_type IN ('person','company')),
        phone TEXT,
        note TEXT,
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK(is_archived IN (0,1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await database.execute('''
      CREATE TABLE ledger_entries (
        id TEXT PRIMARY KEY NOT NULL,
        party_id TEXT NOT NULL,
        direction TEXT NOT NULL CHECK(direction IN ('receivable','payable')),
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        settled_minor INTEGER NOT NULL DEFAULT 0 CHECK(settled_minor >= 0 AND settled_minor <= amount_minor),
        currency_code TEXT NOT NULL DEFAULT 'INR',
        entry_date TEXT NOT NULL,
        due_date TEXT,
        note TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY(party_id) REFERENCES ledger_parties(id) ON DELETE RESTRICT
      )
    ''');
    await database.execute(
        'CREATE INDEX idx_ledger_entries_party_date ON ledger_entries(party_id, entry_date)');
    await database.execute('''
      CREATE TABLE ledger_settlements (
        id TEXT PRIMARY KEY NOT NULL,
        entry_id TEXT NOT NULL,
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        occurred_at TEXT NOT NULL,
        note TEXT,
        account_id TEXT,
        transaction_id TEXT,
        is_reversed INTEGER NOT NULL DEFAULT 0 CHECK(is_reversed IN (0,1)),
        reversed_at TEXT,
        reversal_note TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY(entry_id) REFERENCES ledger_entries(id) ON DELETE RESTRICT,
        FOREIGN KEY(account_id) REFERENCES accounts(id) ON DELETE RESTRICT,
        FOREIGN KEY(transaction_id) REFERENCES money_transactions(id) ON DELETE RESTRICT
      )
    ''');
    await database.execute(
        'CREATE INDEX idx_ledger_settlements_entry_date ON ledger_settlements(entry_id, occurred_at DESC, id DESC)');
    await database.execute('''
      CREATE TABLE transaction_attachments (
        id TEXT PRIMARY KEY NOT NULL,
        transaction_id TEXT NOT NULL,
        encrypted_relative_path TEXT NOT NULL,
        media_type TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY(transaction_id) REFERENCES money_transactions(id) ON DELETE CASCADE
      )
    ''');
    await database.execute('''
      CREATE TABLE recurring_rules (
        id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL,
        kind TEXT NOT NULL CHECK(kind IN ('income','expense','transfer')),
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        currency_code TEXT NOT NULL DEFAULT 'INR',
        frequency TEXT NOT NULL CHECK(frequency IN ('daily','weekly','monthly','yearly')),
        next_due_at TEXT NOT NULL,
        account_id TEXT NOT NULL,
        category_id TEXT,
        destination_account_id TEXT,
        note TEXT,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK(is_active IN (0,1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY(account_id) REFERENCES accounts(id) ON DELETE RESTRICT,
        FOREIGN KEY(category_id) REFERENCES categories(id) ON DELETE RESTRICT,
        FOREIGN KEY(destination_account_id) REFERENCES accounts(id) ON DELETE RESTRICT
      )
    ''');
    await database.execute(
        'CREATE INDEX idx_recurring_due ON recurring_rules(is_active, next_due_at)');
    await database.execute('''
      CREATE TABLE notification_operation_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        operation TEXT NOT NULL CHECK(operation IN ('reconcile','schedule','cancel','verify')),
        outcome TEXT NOT NULL CHECK(outcome IN ('started','success','failed','denied')),
        occurred_at TEXT NOT NULL,
        item_count INTEGER NOT NULL DEFAULT 0 CHECK(item_count >= 0)
      )
    ''');
    await database.execute('''
      CREATE TABLE notification_preferences (
        id INTEGER PRIMARY KEY CHECK(id = 1),
        enabled INTEGER NOT NULL DEFAULT 0 CHECK(enabled IN (0,1)),
        lead_minutes INTEGER NOT NULL DEFAULT 15 CHECK(lead_minutes IN (0,5,10,15,30,60,1440)),
        daily_summary_enabled INTEGER NOT NULL DEFAULT 0 CHECK(daily_summary_enabled IN (0,1)),
        daily_summary_time TEXT NOT NULL DEFAULT '09:00',
        budget_warning_percent INTEGER NOT NULL DEFAULT 80 CHECK(budget_warning_percent BETWEEN 1 AND 99),
        budget_limit_percent INTEGER NOT NULL DEFAULT 100 CHECK(budget_limit_percent BETWEEN 2 AND 100),
        updated_at TEXT NOT NULL
      )
    ''');
    await database.insert('notification_preferences', {
      'id': 1,
      'enabled': 0,
      'lead_minutes': 15,
      'daily_summary_enabled': 0,
      'daily_summary_time': '09:00',
      'budget_warning_percent': 80,
      'budget_limit_percent': 100,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    await database.execute('''
      CREATE TABLE budget_notification_state (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        budget_id TEXT NOT NULL,
        period_start TEXT NOT NULL,
        threshold_percent INTEGER NOT NULL CHECK(threshold_percent BETWEEN 1 AND 100),
        scheduled_at TEXT NOT NULL,
        UNIQUE(budget_id, period_start, threshold_percent),
        FOREIGN KEY(budget_id) REFERENCES budgets(id) ON DELETE RESTRICT
      )
    ''');
    await database.execute('''
      CREATE TABLE audit_events (
        id TEXT PRIMARY KEY NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        action TEXT NOT NULL,
        occurred_at TEXT NOT NULL,
        details_json TEXT
      )
    ''');
    await database.execute(
        'CREATE INDEX idx_txn_occurred ON money_transactions(occurred_at)');
    await database.execute(
        'CREATE INDEX idx_txn_history_stable_order ON money_transactions(occurred_at DESC, created_at DESC, id DESC)');
    await database.execute(
        'CREATE INDEX idx_txn_kind_date ON money_transactions(kind, occurred_at)');
    await database.execute(
        'CREATE INDEX idx_txn_account_date ON money_transactions(account_id, occurred_at)');
    await database.execute(
        'CREATE INDEX idx_txn_category_date ON money_transactions(category_id, occurred_at)');
    await database
        .execute('CREATE INDEX idx_categories_parent ON categories(parent_id)');
    await database.execute(
        'CREATE INDEX idx_attachments_transaction ON transaction_attachments(transaction_id)');
    await seedDefaultCategories(database);
  }

  /// Adds the built-in category catalogue without overwriting user data.
  /// Stable IDs make the operation idempotent across retries and upgrades.
  static Future<void> seedDefaultCategories(dynamic database) async {
    const roots = <({String id, String name, String kind})>[
      (id: 'sys_exp_food', name: 'Food & Dining', kind: 'expense'),
      (id: 'sys_exp_transport', name: 'Transport', kind: 'expense'),
      (id: 'sys_exp_shopping', name: 'Shopping', kind: 'expense'),
      (id: 'sys_exp_bills', name: 'Bills & Utilities', kind: 'expense'),
      (id: 'sys_exp_health', name: 'Health & Medical', kind: 'expense'),
      (id: 'sys_exp_home', name: 'Home & Living', kind: 'expense'),
      (id: 'sys_exp_entertainment', name: 'Entertainment', kind: 'expense'),
      (id: 'sys_exp_education', name: 'Education', kind: 'expense'),
      (id: 'sys_exp_personal', name: 'Personal Care', kind: 'expense'),
      (id: 'sys_exp_travel', name: 'Travel', kind: 'expense'),
      (id: 'sys_inc_salary', name: 'Salary', kind: 'income'),
      (id: 'sys_inc_business', name: 'Business', kind: 'income'),
      (id: 'sys_inc_investment', name: 'Investment', kind: 'income'),
      (id: 'sys_inc_gift', name: 'Gift', kind: 'income'),
      (id: 'sys_inc_other', name: 'Other Income', kind: 'income'),
    ];
    const children = <({String id, String name, String parentId})>[
      (id: 'sys_exp_food_groceries', name: 'Groceries', parentId: 'sys_exp_food'),
      (id: 'sys_exp_food_restaurants', name: 'Restaurants', parentId: 'sys_exp_food'),
      (id: 'sys_exp_food_cafe', name: 'Cafe & Snacks', parentId: 'sys_exp_food'),
      (id: 'sys_exp_transport_fuel', name: 'Fuel', parentId: 'sys_exp_transport'),
      (id: 'sys_exp_transport_public', name: 'Public Transport', parentId: 'sys_exp_transport'),
      (id: 'sys_exp_transport_maintenance', name: 'Vehicle Maintenance', parentId: 'sys_exp_transport'),
      (id: 'sys_exp_shopping_clothing', name: 'Clothing', parentId: 'sys_exp_shopping'),
      (id: 'sys_exp_bills_electricity', name: 'Electricity', parentId: 'sys_exp_bills'),
      (id: 'sys_exp_bills_mobile', name: 'Mobile & Internet', parentId: 'sys_exp_bills'),
      (id: 'sys_exp_health_medicine', name: 'Medicine', parentId: 'sys_exp_health'),
      (id: 'sys_exp_home_rent', name: 'Rent', parentId: 'sys_exp_home'),
      (id: 'sys_exp_entertainment_movies', name: 'Movies & Events', parentId: 'sys_exp_entertainment'),
      (id: 'sys_exp_education_fees', name: 'Fees & Courses', parentId: 'sys_exp_education'),
      (id: 'sys_exp_personal_grooming', name: 'Grooming', parentId: 'sys_exp_personal'),
      (id: 'sys_exp_travel_stay', name: 'Hotel & Stay', parentId: 'sys_exp_travel'),
    ];
    final now = DateTime.now().toUtc().toIso8601String();
    for (final item in roots) {
      final existing = await database.query(
        'categories', columns: ['id'], where: 'id = ?', whereArgs: [item.id], limit: 1,
      );
      if (existing.isEmpty) {
        await database.insert('categories', {
          'id': item.id, 'name': item.name, 'kind': item.kind,
          'parent_id': null, 'is_system': 1, 'is_archived': 0,
          'created_at': now, 'updated_at': now,
        });
      }
    }
    for (final item in children) {
      final existing = await database.query(
        'categories', columns: ['id'], where: 'id = ?', whereArgs: [item.id], limit: 1,
      );
      if (existing.isEmpty) {
        await database.insert('categories', {
          'id': item.id, 'name': item.name, 'kind': 'expense',
          'parent_id': item.parentId, 'is_system': 1, 'is_archived': 0,
          'created_at': now, 'updated_at': now,
        });
      }
    }
  }

  static Future<void> migrate(
      dynamic database, int oldVersion, int newVersion) async {
    if (oldVersion < 2 && newVersion >= 2) {
      await database.execute('''
        CREATE TABLE IF NOT EXISTS audit_events (
          id TEXT PRIMARY KEY NOT NULL,
          entity_type TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          action TEXT NOT NULL,
          occurred_at TEXT NOT NULL,
          details_json TEXT
        )
      ''');
    }
    if (oldVersion < 3 && newVersion >= 3) {
      await database.execute('''
        CREATE TABLE IF NOT EXISTS budgets (
          id TEXT PRIMARY KEY NOT NULL,
          name TEXT NOT NULL,
          period_type TEXT NOT NULL CHECK(period_type IN ('weekly','monthly','yearly')),
          period_start TEXT NOT NULL,
          period_end TEXT NOT NULL,
          amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
          category_id TEXT,
          is_archived INTEGER NOT NULL DEFAULT 0 CHECK(is_archived IN (0,1)),
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY(category_id) REFERENCES categories(id) ON DELETE RESTRICT
        )
      ''');
    }
    if (oldVersion < 4 && newVersion >= 4) {
      await database.execute('''CREATE TABLE IF NOT EXISTS ledger_parties (
        id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL,
        party_type TEXT NOT NULL CHECK(party_type IN ('person','company')),
        phone TEXT, note TEXT, is_archived INTEGER NOT NULL DEFAULT 0 CHECK(is_archived IN (0,1)),
        created_at TEXT NOT NULL, updated_at TEXT NOT NULL)''');
      await database.execute('''CREATE TABLE IF NOT EXISTS ledger_entries (
        id TEXT PRIMARY KEY NOT NULL, party_id TEXT NOT NULL,
        direction TEXT NOT NULL CHECK(direction IN ('receivable','payable')),
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        settled_minor INTEGER NOT NULL DEFAULT 0 CHECK(settled_minor >= 0 AND settled_minor <= amount_minor),
        currency_code TEXT NOT NULL DEFAULT 'INR', entry_date TEXT NOT NULL, due_date TEXT,
        note TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
        FOREIGN KEY(party_id) REFERENCES ledger_parties(id) ON DELETE RESTRICT)''');
      await database.execute(
          'CREATE INDEX IF NOT EXISTS idx_ledger_entries_party_date ON ledger_entries(party_id, entry_date)');
    }
    if (oldVersion < 5 && newVersion >= 5) {
      await database.execute('''CREATE TABLE IF NOT EXISTS recurring_rules (
        id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL,
        kind TEXT NOT NULL CHECK(kind IN ('income','expense','transfer')),
        amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
        currency_code TEXT NOT NULL DEFAULT 'INR',
        frequency TEXT NOT NULL CHECK(frequency IN ('daily','weekly','monthly','yearly')),
        next_due_at TEXT NOT NULL,
        account_id TEXT NOT NULL,
        category_id TEXT,
        destination_account_id TEXT,
        note TEXT,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK(is_active IN (0,1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY(account_id) REFERENCES accounts(id) ON DELETE RESTRICT,
        FOREIGN KEY(category_id) REFERENCES categories(id) ON DELETE RESTRICT,
        FOREIGN KEY(destination_account_id) REFERENCES accounts(id) ON DELETE RESTRICT
      )''');
      await database.execute(
          'CREATE INDEX IF NOT EXISTS idx_recurring_due ON recurring_rules(is_active, next_due_at)');
    }
    if (oldVersion < 6 && newVersion >= 6) {
      await database.execute('''
        CREATE INDEX IF NOT EXISTS idx_txn_history_order
        ON money_transactions(occurred_at DESC, created_at DESC)
      ''');
    }
    if (oldVersion < 7 && newVersion >= 7) {
      await database.execute('DROP INDEX IF EXISTS idx_txn_history_order');
      await database.execute('''
        CREATE INDEX IF NOT EXISTS idx_txn_history_stable_order
        ON money_transactions(occurred_at DESC, created_at DESC, id DESC)
      ''');
    }
    if (oldVersion < 8 && newVersion >= 8) {
      await database.execute('''
        CREATE TABLE IF NOT EXISTS notification_preferences (
          id INTEGER PRIMARY KEY CHECK(id = 1),
          enabled INTEGER NOT NULL DEFAULT 0 CHECK(enabled IN (0,1)),
          lead_minutes INTEGER NOT NULL DEFAULT 15 CHECK(lead_minutes IN (0,5,10,15,30,60,1440)),
          daily_summary_enabled INTEGER NOT NULL DEFAULT 0 CHECK(daily_summary_enabled IN (0,1)),
          daily_summary_time TEXT NOT NULL DEFAULT '09:00',
          updated_at TEXT NOT NULL
        )
      ''');
      await database.insert('notification_preferences', {
        'id': 1,
        'enabled': 0,
        'lead_minutes': 15,
        'daily_summary_enabled': 0,
        'daily_summary_time': '09:00',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
    if (oldVersion < 9 && newVersion >= 9) {
      await database.execute('''
        CREATE TABLE IF NOT EXISTS notification_operation_log (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          operation TEXT NOT NULL CHECK(operation IN ('reconcile','schedule','cancel','verify')),
          outcome TEXT NOT NULL CHECK(outcome IN ('started','success','failed','denied')),
          occurred_at TEXT NOT NULL,
          item_count INTEGER NOT NULL DEFAULT 0 CHECK(item_count >= 0)
        )
      ''');
    }
    if (oldVersion < 10 && newVersion >= 10) {
      // SQLite cannot alter a CHECK constraint in place. Rebuild only this
      // operational table and preserve all existing bounded history rows.
      await database.execute('''
        CREATE TABLE notification_operation_log_v10 (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          operation TEXT NOT NULL CHECK(operation IN ('reconcile','schedule','cancel','verify')),
          outcome TEXT NOT NULL CHECK(outcome IN ('started','success','failed','denied')),
          occurred_at TEXT NOT NULL,
          item_count INTEGER NOT NULL DEFAULT 0 CHECK(item_count >= 0)
        )
      ''');
      await database.execute('''
        INSERT INTO notification_operation_log_v10
          (id, operation, outcome, occurred_at, item_count)
        SELECT id, operation, outcome, occurred_at, item_count
        FROM notification_operation_log
      ''');
      await database.execute('DROP TABLE notification_operation_log');
      await database.execute(
          'ALTER TABLE notification_operation_log_v10 RENAME TO notification_operation_log');
    }
    if (oldVersion < 11 && newVersion >= 11) {
      await database.execute('''
        CREATE TABLE IF NOT EXISTS ledger_settlements (
          id TEXT PRIMARY KEY NOT NULL,
          entry_id TEXT NOT NULL,
          amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
          occurred_at TEXT NOT NULL,
          note TEXT,
          created_at TEXT NOT NULL,
          FOREIGN KEY(entry_id) REFERENCES ledger_entries(id) ON DELETE RESTRICT
        )
      ''');
      await database.execute('''
        CREATE INDEX IF NOT EXISTS idx_ledger_settlements_entry_date
        ON ledger_settlements(entry_id, occurred_at DESC, id DESC)
      ''');
    }
    if (oldVersion < 12 && newVersion >= 12) {
      await database.execute(
        'ALTER TABLE ledger_settlements ADD COLUMN account_id TEXT REFERENCES accounts(id) ON DELETE RESTRICT',
      );
      await database.execute(
        'ALTER TABLE ledger_settlements ADD COLUMN transaction_id TEXT REFERENCES money_transactions(id) ON DELETE RESTRICT',
      );
      await database.execute('''
        CREATE INDEX IF NOT EXISTS idx_ledger_settlements_account
        ON ledger_settlements(account_id, occurred_at DESC)
      ''');
    }
    if (oldVersion < 13 && newVersion >= 13) {
      await database.execute(
        'ALTER TABLE ledger_settlements ADD COLUMN is_reversed INTEGER NOT NULL DEFAULT 0 CHECK(is_reversed IN (0,1))',
      );
      await database.execute(
        'ALTER TABLE ledger_settlements ADD COLUMN reversed_at TEXT',
      );
      await database.execute(
        'ALTER TABLE ledger_settlements ADD COLUMN reversal_note TEXT',
      );
    }
    if (oldVersion < 14 && newVersion >= 14) {
      await database.execute(
        'ALTER TABLE accounts ADD COLUMN account_last4 TEXT',
      );
      await database.execute('''
        CREATE INDEX IF NOT EXISTS idx_accounts_last4_active
        ON accounts(account_last4) WHERE is_archived = 0
      ''');
    }
    if (oldVersion < 15 && newVersion >= 15) {
      // Existing budgets were created with INR-only UI and spentMinor logic.
      // Preserve their historical meaning while enabling explicit currencies
      // for budgets created after this migration.
      await database.execute(
        "ALTER TABLE budgets ADD COLUMN currency_code TEXT NOT NULL DEFAULT 'INR' CHECK(length(currency_code) = 3 AND currency_code NOT GLOB '*[^A-Z]*')",
      );
    }
    if (oldVersion < 16 && newVersion >= 16) {
      await database.execute('''
        CREATE TABLE IF NOT EXISTS budget_notification_state (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          budget_id TEXT NOT NULL,
          period_start TEXT NOT NULL,
          threshold_percent INTEGER NOT NULL CHECK(threshold_percent IN (80,100)),
          scheduled_at TEXT NOT NULL,
          UNIQUE(budget_id, period_start, threshold_percent),
          FOREIGN KEY(budget_id) REFERENCES budgets(id) ON DELETE RESTRICT
        )
      ''');
    }
    if (oldVersion < 17 && newVersion >= 17) {
      await database.execute(
        'ALTER TABLE notification_preferences ADD COLUMN budget_warning_percent INTEGER NOT NULL DEFAULT 80 CHECK(budget_warning_percent BETWEEN 1 AND 99)',
      );
      await database.execute(
        'ALTER TABLE notification_preferences ADD COLUMN budget_limit_percent INTEGER NOT NULL DEFAULT 100 CHECK(budget_limit_percent BETWEEN 2 AND 100)',
      );
    }
    if (oldVersion < 18 && newVersion >= 18) {
      await database.execute('''
        CREATE TABLE budget_notification_state_v18 (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          budget_id TEXT NOT NULL,
          period_start TEXT NOT NULL,
          threshold_percent INTEGER NOT NULL CHECK(threshold_percent BETWEEN 1 AND 100),
          scheduled_at TEXT NOT NULL,
          UNIQUE(budget_id, period_start, threshold_percent),
          FOREIGN KEY(budget_id) REFERENCES budgets(id) ON DELETE RESTRICT
        )
      ''');
      await database.execute(
        'INSERT INTO budget_notification_state_v18 '
        '(id, budget_id, period_start, threshold_percent, scheduled_at) '
        'SELECT id, budget_id, period_start, threshold_percent, scheduled_at '
        'FROM budget_notification_state',
      );
      await database.execute('DROP TABLE budget_notification_state');
      await database.execute(
        'ALTER TABLE budget_notification_state_v18 RENAME TO budget_notification_state',
      );
    }
    if (oldVersion < 19 && newVersion >= 19) {
      await seedDefaultCategories(database);
    }
    if (newVersion > oldVersion) {
      await database.update(
        'mmm_profile_metadata',
        {'schema_version': newVersion},
        where: 'schema_version = ?',
        whereArgs: [oldVersion],
      );
    }
  }
}
