import 'dart:convert';
import '../../../core/database/profile_database.dart';
import '../../../core/profiles/profile_id.dart';

class AccountRecord {
  const AccountRecord({
    required this.id,
    required this.name,
    required this.type,
    required this.openingBalanceMinor,
    this.currencyCode = 'INR',
    this.accountLast4,
  });

  final String id;
  final String name;
  final String type;
  final int openingBalanceMinor;
  final String currencyCode;
  final String? accountLast4;
}

class CategoryRecord {
  const CategoryRecord({
    required this.id,
    required this.name,
    required this.kind,
    this.parentId,
    this.iconCodePoint,
    this.colorArgb,
  });

  final String id;
  final String name;
  final String kind;
  final String? parentId;
  final int? iconCodePoint;
  final int? colorArgb;
}

class MoneyTransactionRecord {
  const MoneyTransactionRecord({
    required this.id,
    required this.kind,
    required this.amountMinor,
    required this.occurredAt,
    required this.accountId,
    this.currencyCode = 'INR',
    this.categoryId,
    this.destinationAccountId,
    this.note,
    this.counterpartyName,
    this.referenceCode,
  });

  final String id;
  final String kind;
  final int amountMinor;
  final String occurredAt;
  final String accountId;
  final String currencyCode;
  final String? categoryId;
  final String? destinationAccountId;
  final String? note;
  final String? counterpartyName;
  final String? referenceCode;

  Map<String, Object?> toMap(DateTime now) => {
        'id': id,
        'kind': kind,
        'amount_minor': amountMinor,
        'currency_code': currencyCode,
        'occurred_at': occurredAt,
        'note': note,
        'category_id': categoryId,
        'account_id': accountId,
        'destination_account_id': destinationAccountId,
        'counterparty_name': counterpartyName,
        'reference_code': referenceCode,
        'created_at': now.toUtc().toIso8601String(),
        'updated_at': now.toUtc().toIso8601String(),
      };
}

abstract base class _ProfileRepository {
  _ProfileRepository(this.profileId, this.database);

  final ProfileId profileId;
  final ProfileDatabaseHandle database;

  void ensureOwner() {
    assertProfileOwnership(requested: profileId, handle: database);
  }
}

class AccountBalance {
  const AccountBalance({
    required this.accountId,
    required this.currencyCode,
    required this.openingBalanceMinor,
    required this.incomeMinor,
    required this.expenseMinor,
    required this.transferInMinor,
    required this.transferOutMinor,
  });

  final String accountId;
  final String currencyCode;
  final int openingBalanceMinor;
  final int incomeMinor;
  final int expenseMinor;
  final int transferInMinor;
  final int transferOutMinor;

  int get currentBalanceMinor =>
      openingBalanceMinor +
      incomeMinor -
      expenseMinor +
      transferInMinor -
      transferOutMinor;
}

class FinancialIntegrityFinding {
  const FinancialIntegrityFinding({
    required this.code,
    required this.entityType,
    required this.entityId,
    required this.message,
  });

  final String code;
  final String entityType;
  final String entityId;
  final String message;
}

final class FinancialIntegrityAuditRepository extends _ProfileRepository {
  FinancialIntegrityAuditRepository(super.profileId, super.database);

  /// Read-only integrity audit. It never repairs or mutates financial records.
  Future<List<FinancialIntegrityFinding>> run() async {
    ensureOwner();
    final findings = <FinancialIntegrityFinding>[];

    Future<void> collect(
      String sql,
      String code,
      String entityType,
      String message,
    ) async {
      final rows = await database.rawQuery(sql);
      for (final row in rows) {
        findings.add(FinancialIntegrityFinding(
          code: code,
          entityType: entityType,
          entityId: row['entity_id'] as String,
          message: message,
        ));
      }
    }

    await collect('''
      SELECT e.id AS entity_id
      FROM ledger_entries e
      LEFT JOIN ledger_settlements s
        ON s.entry_id = e.id AND s.is_reversed = 0
      GROUP BY e.id, e.settled_minor
      HAVING e.settled_minor != COALESCE(SUM(s.amount_minor), 0)
    ''', 'ledger_settled_total_mismatch', 'ledger_entry',
        'Stored settled amount does not match active settlement history.');

    await collect('''
      SELECT e.id AS entity_id
      FROM ledger_entries e
      JOIN ledger_settlements s ON s.entry_id = e.id AND s.is_reversed = 0
      GROUP BY e.id, e.amount_minor
      HAVING COALESCE(SUM(s.amount_minor), 0) > e.amount_minor
    ''', 'ledger_active_settlement_overpayment', 'ledger_entry',
        'Active settlement history exceeds the ledger entry amount.');

    await collect('''
      SELECT e.id AS entity_id
      FROM ledger_entries e
      WHERE e.amount_minor IS NULL OR e.amount_minor <= 0
    ''', 'ledger_entry_amount_out_of_bounds', 'ledger_entry',
        'Ledger entry amount must be greater than zero.');

    await collect('''
      SELECT e.id AS entity_id
      FROM ledger_entries e
      WHERE e.direction IS NULL OR e.direction NOT IN ('receivable', 'payable')
    ''', 'ledger_entry_direction_invalid', 'ledger_entry',
        'Ledger entry direction is not a supported receivable/payable value.');

    await collect('''
      SELECT e.id AS entity_id
      FROM ledger_entries e
      WHERE e.currency_code IS NULL
         OR length(e.currency_code) != 3
         OR e.currency_code GLOB '*[^A-Z]*'
    ''', 'ledger_entry_currency_code_invalid', 'ledger_entry',
        'Ledger entry currency code must contain exactly three uppercase ASCII letters.');

    await collect('''
      SELECT e.id AS entity_id
      FROM ledger_entries e
      JOIN ledger_parties p ON p.id = e.party_id
      WHERE p.is_archived = 1
    ''', 'ledger_entry_party_archived', 'ledger_entry',
        'Ledger entry references an archived party.');

    await collect('''
      SELECT e.id AS entity_id
      FROM ledger_entries e
      WHERE e.settled_minor IS NULL OR e.settled_minor < 0
         OR e.settled_minor > e.amount_minor
    ''', 'ledger_settled_amount_out_of_bounds', 'ledger_entry',
        'Stored settled amount is outside the ledger entry amount bounds.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      JOIN ledger_entries e ON e.id = s.entry_id
      WHERE s.amount_minor <= 0 OR s.amount_minor > e.amount_minor
    ''', 'ledger_settlement_amount_out_of_bounds', 'ledger_settlement',
        'Settlement amount is not positive or exceeds its ledger entry total.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      LEFT JOIN ledger_entries e ON e.id = s.entry_id
      WHERE e.id IS NULL
    ''', 'ledger_settlement_entry_missing', 'ledger_settlement',
        'Settlement references a ledger entry that does not exist.');

    await collect('''
      SELECT e.id AS entity_id
      FROM ledger_entries e
      LEFT JOIN ledger_parties p ON p.id = e.party_id
      WHERE p.id IS NULL
    ''', 'ledger_entry_party_missing', 'ledger_entry',
        'Ledger entry references a party that does not exist.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      JOIN ledger_entries e ON e.id = s.entry_id
      LEFT JOIN ledger_parties p ON p.id = e.party_id
      WHERE p.id IS NULL
    ''', 'ledger_settlement_party_missing', 'ledger_settlement',
        'Settlement parent ledger entry references a party that does not exist.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      LEFT JOIN accounts a ON a.id = s.account_id
      WHERE s.account_id IS NOT NULL AND a.id IS NULL
    ''', 'ledger_settlement_account_missing', 'ledger_settlement',
        'Settlement references an account that does not exist.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      JOIN ledger_entries e ON e.id = s.entry_id
      JOIN accounts a ON a.id = s.account_id
      WHERE s.account_id IS NOT NULL
        AND a.currency_code IS NOT e.currency_code
    ''', 'ledger_settlement_account_currency_mismatch', 'ledger_settlement',
        'Settlement account currency does not match its ledger entry currency.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      LEFT JOIN money_transactions t ON t.id = s.transaction_id
      WHERE t.id IS NULL OR
        t.reference_code IS NOT ('ledger:' || s.id)
    ''',
        'ledger_settlement_transaction_reference_mismatch',
        'ledger_settlement',
        'Settlement original transaction reference does not match its settlement ID.');

    await collect('''
      WITH stored AS (
        SELECT party_id, currency_code, direction,
               SUM(settled_minor) AS settled_total
        FROM ledger_entries
        GROUP BY party_id, currency_code, direction
      ),
      history AS (
        SELECT e.party_id, e.currency_code, e.direction,
               SUM(s.amount_minor) AS settlement_total
        FROM ledger_settlements s
        JOIN ledger_entries e ON e.id = s.entry_id
        WHERE s.is_reversed = 0
        GROUP BY e.party_id, e.currency_code, e.direction
      ),
      mismatches AS (
        SELECT st.party_id
        FROM stored st
        LEFT JOIN history h
          ON h.party_id = st.party_id
         AND h.currency_code IS st.currency_code
         AND h.direction IS st.direction
        WHERE st.settled_total != COALESCE(h.settlement_total, 0)
        UNION
        SELECT h.party_id
        FROM history h
        LEFT JOIN stored st
          ON st.party_id = h.party_id
         AND st.currency_code IS h.currency_code
         AND st.direction IS h.direction
        WHERE st.party_id IS NULL AND h.settlement_total != 0
      )
      SELECT party_id AS entity_id FROM mismatches
    ''', 'ledger_party_settlement_aggregate_mismatch', 'ledger_party',
        'Party settlement totals do not match active settlement history within currency and direction.');

    await collect('''
      WITH entry_totals AS (
        SELECT party_id, currency_code, direction,
               SUM(amount_minor) AS entry_total
        FROM ledger_entries
        GROUP BY party_id, currency_code, direction
      ),
      settlement_totals AS (
        SELECT e.party_id, e.currency_code, e.direction,
               SUM(s.amount_minor) AS settlement_total
        FROM ledger_settlements s
        JOIN ledger_entries e ON e.id = s.entry_id
        WHERE s.is_reversed = 0
        GROUP BY e.party_id, e.currency_code, e.direction
      )
      SELECT st.party_id AS entity_id
      FROM settlement_totals st
      JOIN entry_totals et
        ON et.party_id = st.party_id
       AND et.currency_code IS st.currency_code
       AND et.direction IS st.direction
      WHERE st.settlement_total > et.entry_total
    ''', 'ledger_party_settlement_aggregate_overpayment', 'ledger_party',
        'Active settlement history exceeds the party ledger-entry total within currency and direction.');

    await collect('''
      WITH expected AS (
        SELECT s.account_id, e.currency_code,
               SUM(CASE
                 WHEN s.is_reversed = 1 THEN 0
                 WHEN e.direction = 'receivable' THEN s.amount_minor
                 ELSE -s.amount_minor
               END) AS expected_minor
        FROM ledger_settlements s
        JOIN ledger_entries e ON e.id = s.entry_id
        GROUP BY s.account_id, e.currency_code
      ),
      movements AS (
        SELECT original.account_id, original.currency_code,
               CASE WHEN original.kind = 'income'
                 THEN original.amount_minor ELSE -original.amount_minor END
                 AS amount_minor
        FROM ledger_settlements s
        JOIN ledger_entries e ON e.id = s.entry_id
        JOIN money_transactions original ON original.id = s.transaction_id
        WHERE original.is_deleted = 0
        UNION ALL
        SELECT reversal.account_id, reversal.currency_code,
               CASE WHEN reversal.kind = 'income'
                 THEN reversal.amount_minor ELSE -reversal.amount_minor END
                 AS amount_minor
        FROM ledger_settlements s
        JOIN ledger_entries e ON e.id = s.entry_id
        JOIN money_transactions reversal
          ON reversal.reference_code = 'ledger-reversal:' || s.id
        WHERE reversal.is_deleted = 0
      ),
      actual AS (
        SELECT account_id, currency_code, SUM(amount_minor) AS actual_minor
        FROM movements
        GROUP BY account_id, currency_code
      ),
      mismatches AS (
        SELECT expected.account_id
        FROM expected
        LEFT JOIN actual
          ON actual.account_id IS expected.account_id
         AND actual.currency_code IS expected.currency_code
        WHERE expected.expected_minor != COALESCE(actual.actual_minor, 0)
        UNION
        SELECT actual.account_id
        FROM actual
        LEFT JOIN expected
          ON expected.account_id IS actual.account_id
         AND expected.currency_code IS actual.currency_code
        WHERE expected.account_id IS NULL
          AND actual.actual_minor != 0
      )
      SELECT account_id AS entity_id FROM mismatches
    ''', 'ledger_settlement_account_balance_impact_mismatch', 'account',
        'Settlement-linked finance transaction movements do not reconcile to active ledger settlements by account and currency.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      JOIN ledger_entries e ON e.id = s.entry_id
      LEFT JOIN money_transactions t ON t.id = s.transaction_id
      WHERE s.is_reversed = 0 AND (
        t.id IS NULL OR t.is_deleted != 0 OR
        t.amount_minor != s.amount_minor OR
        t.account_id IS NOT s.account_id OR
        t.currency_code != e.currency_code OR
        t.kind != CASE WHEN e.direction = 'receivable' THEN 'income' ELSE 'expense' END
      )
    ''', 'ledger_settlement_transaction_mismatch', 'ledger_settlement',
        'Settlement does not match its linked active finance transaction.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      WHERE s.transaction_id IS NOT NULL
        AND EXISTS (
          SELECT 1
          FROM ledger_settlements other
          WHERE other.transaction_id = s.transaction_id
            AND other.id <> s.id
        )
    ''',
        'ledger_settlement_duplicate_transaction_reference',
        'ledger_settlement',
        'Multiple settlements reference the same finance transaction.');

    await collect('''
      SELECT t.id AS entity_id
      FROM money_transactions t
      WHERE substr(COALESCE(t.reference_code, ''), 1, 7) = 'ledger:'
        AND NOT EXISTS (
          SELECT 1
          FROM ledger_settlements s
          WHERE s.transaction_id = t.id
            AND t.reference_code = 'ledger:' || s.id
        )
    ''', 'orphan_ledger_settlement_transaction', 'transaction',
        'A finance transaction carries a ledger settlement reference but is not the matching transaction for that settlement.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      JOIN ledger_entries e ON e.id = s.entry_id
      LEFT JOIN money_transactions t ON t.id = s.transaction_id
      WHERE s.is_reversed = 1 AND (
        t.id IS NULL OR t.is_deleted != 0 OR
        t.amount_minor != s.amount_minor OR
        t.account_id IS NOT s.account_id OR
        t.currency_code != e.currency_code OR
        t.kind != CASE WHEN e.direction = 'receivable' THEN 'income' ELSE 'expense' END
      )
    ''',
        'ledger_reversed_settlement_original_transaction_mismatch',
        'ledger_settlement',
        'Reversed settlement does not match its original active finance transaction.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      JOIN ledger_entries e ON e.id = s.entry_id
      WHERE
        (s.is_reversed = 1 AND (
          s.reversed_at IS NULL OR
          (SELECT COUNT(*)
           FROM money_transactions r
           WHERE r.reference_code = 'ledger-reversal:' || s.id) != 1 OR
          EXISTS (
            SELECT 1
            FROM money_transactions r
            WHERE r.reference_code = 'ledger-reversal:' || s.id
              AND (
                r.is_deleted != 0 OR
                r.amount_minor != s.amount_minor OR
                r.account_id IS NOT s.account_id OR
                r.currency_code != e.currency_code OR
                r.kind != CASE
                  WHEN e.direction = 'receivable' THEN 'expense'
                  ELSE 'income'
                END OR
                r.destination_account_id IS NOT NULL OR
                r.category_id IS NOT NULL
              )
          )
        )) OR
        (s.is_reversed = 0 AND EXISTS (
          SELECT 1
          FROM money_transactions r
          WHERE r.reference_code = 'ledger-reversal:' || s.id
        ))
    ''', 'ledger_settlement_reversal_transaction_mismatch', 'ledger_settlement',
        'Reversed settlement does not have exactly one matching active reversal transaction, or an active settlement has a reversal transaction.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      WHERE s.is_reversed = 1 AND EXISTS (
        SELECT 1
        FROM money_transactions r
        JOIN ledger_settlements linked ON linked.transaction_id = r.id
        WHERE r.reference_code = 'ledger-reversal:' || s.id
      )
    ''',
        'ledger_reversal_transaction_reused_by_settlement',
        'ledger_settlement',
        'A reversal transaction is also linked as a settlement original transaction.');

    await collect('''
      SELECT t.id AS entity_id
      FROM money_transactions t
      WHERE substr(COALESCE(t.reference_code, ''), 1, 16) = 'ledger-reversal:'
        AND NOT EXISTS (
          SELECT 1
          FROM ledger_settlements s
          WHERE t.reference_code = 'ledger-reversal:' || s.id
        )
    ''', 'orphan_ledger_reversal_transaction', 'transaction',
        'A ledger reversal transaction references no existing settlement.');

    await collect('''
      SELECT s.id AS entity_id
      FROM ledger_settlements s
      LEFT JOIN money_transactions original
        ON original.id = s.transaction_id
      WHERE original.id IS NULL
         OR original.occurred_at IS NOT s.occurred_at
         OR (
           s.is_reversed = 1 AND (
             s.reversed_at IS NULL OR
             (SELECT COUNT(*)
              FROM money_transactions reversal
              WHERE reversal.reference_code = 'ledger-reversal:' || s.id) != 1 OR
             EXISTS (
               SELECT 1
               FROM money_transactions reversal
               WHERE reversal.reference_code = 'ledger-reversal:' || s.id
                 AND reversal.occurred_at IS NOT s.reversed_at
             )
           )
         )
    ''', 'ledger_settlement_lifecycle_timestamp_mismatch', 'ledger_settlement',
        'Original and reversal transaction timestamps must match their settlement lifecycle timestamps.');

    await collect('''
      SELECT t.id AS entity_id
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.is_deleted = 0 AND (
        src.id IS NULL OR src.currency_code != t.currency_code OR
        (t.kind = 'transfer' AND (
          dst.id IS NULL OR dst.id = src.id OR
          dst.currency_code != t.currency_code OR t.category_id IS NOT NULL
        )) OR
        (t.kind != 'transfer' AND t.destination_account_id IS NOT NULL) OR
        (t.category_id IS NOT NULL AND (
          c.id IS NULL OR c.kind != t.kind
        ))
      )
    ''', 'transaction_reference_mismatch', 'transaction',
        'Transaction account, currency, destination or category references are inconsistent.');

    await collect('''
      SELECT a.id AS entity_id
      FROM accounts a
      WHERE a.opening_balance_minor IS NULL
         OR typeof(a.opening_balance_minor) != 'integer'
         OR a.currency_code IS NULL
         OR length(a.currency_code) != 3
         OR a.currency_code GLOB '*[^A-Z]*'
    ''', 'account_opening_balance_value_invalid', 'account',
        'Account opening balance must be an integer minor-unit value and its currency code must be three uppercase ASCII letters.');

    await collect('''
      SELECT t.id AS entity_id
      FROM money_transactions t
      WHERE t.is_deleted = 0 AND (
        t.amount_minor IS NULL OR
        typeof(t.amount_minor) != 'integer' OR t.amount_minor <= 0 OR
        t.kind IS NULL OR t.kind NOT IN ('income', 'expense', 'transfer') OR
        t.currency_code IS NULL OR length(t.currency_code) != 3 OR
        t.currency_code GLOB '*[^A-Z]*'
      )
    ''', 'account_transaction_balance_contribution_invalid', 'transaction',
        'Active transaction balance contributions require a positive integer minor-unit amount, a supported kind, and a valid currency code.');

    await collect('''
      SELECT b.id AS entity_id
      FROM budgets b
      LEFT JOIN categories c ON c.id = b.category_id
      WHERE b.is_archived = 0 AND (
        b.period_end <= b.period_start OR
        length(b.currency_code) != 3 OR
        b.currency_code GLOB '*[^A-Z]*' OR
        (b.category_id IS NOT NULL AND (c.id IS NULL OR c.kind != 'expense'))
      )
    ''', 'budget_configuration_mismatch', 'budget',
        'Budget period or linked expense category is inconsistent.');

    return findings;
  }
}

final class AccountRepository extends _ProfileRepository {
  AccountRepository(super.profileId, super.database);

  Future<void> create(AccountRecord account) async {
    ensureOwner();
    final id = account.id.trim();
    final name = account.name.trim();
    if (id.isEmpty) throw ArgumentError('Account ID is required.');
    if (name.isEmpty) {
      throw ArgumentError.value(
          account.name, 'name', 'Account name cannot be empty.');
    }
    if (!{'bank', 'cash', 'savings', 'credit', 'other'}.contains(account.type)) {
      throw ArgumentError.value(account.type, 'type', 'Unsupported account type.');
    }
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(account.currencyCode)) {
      throw ArgumentError.value(
        account.currencyCode,
        'currencyCode',
        'Currency code must be exactly three uppercase ASCII letters.',
      );
    }
    final normalizedLast4 = _normalizeLast4(account.accountLast4);
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('accounts', {
      'id': id,
      'name': name,
      'account_type': account.type,
      'account_last4': normalizedLast4,
      'currency_code': account.currencyCode,
      'opening_balance_minor': account.openingBalanceMinor,
      'created_at': now,
      'updated_at': now,
    });
  }

  String? _normalizeLast4(String? value) {
    final clean = value?.trim();
    if (clean == null || clean.isEmpty) return null;
    if (!RegExp(r'^\d{4}.hasMatch(clean)) {
      throw ArgumentError(
          'Bank account suffix must contain exactly four digits.');
    }
    return clean;
  }

  Future<void> updateAccountLast4(String id, String? last4) async {
    ensureOwner();
    await database.update(
      'accounts',
      {
        'account_last4': _normalizeLast4(last4),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'accounts',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'name COLLATE NOCASE ASC',
    );
  }

  Future<AccountBalance> balance(String accountId) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.id = ?
      GROUP BY a.id
    ''', [accountId]);
    if (rows.isEmpty) throw StateError('Account not found in this profile.');
    final row = rows.first;
    int value(String key) => (row[key] as num).toInt();
    return AccountBalance(
      accountId: row['account_id'] as String,
      currencyCode: row['currency_code'] as String,
      openingBalanceMinor: value('opening_balance_minor'),
      incomeMinor: value('income_minor'),
      expenseMinor: value('expense_minor'),
      transferInMinor: value('transfer_in_minor'),
      transferOutMinor: value('transfer_out_minor'),
    );
  }

  Future<List<AccountBalance>> allBalances() async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id
      ORDER BY a.name COLLATE NOCASE ASC
    ''');
    int value(Map<String, Object?> row, String key) =>
        (row[key] as num).toInt();
    return rows
        .map((row) => AccountBalance(
              accountId: row['account_id'] as String,
              currencyCode: row['currency_code'] as String,
              openingBalanceMinor: value(row, 'opening_balance_minor'),
              incomeMinor: value(row, 'income_minor'),
              expenseMinor: value(row, 'expense_minor'),
              transferInMinor: value(row, 'transfer_in_minor'),
              transferOutMinor: value(row, 'transfer_out_minor'),
            ))
        .toList();
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Account name is required.');
    await database.update(
      'accounts',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final accounts = await txn.query(
        'accounts',
        columns: ['id', 'is_archived'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (accounts.isEmpty || accounts.first['is_archived'] == 1) {
        throw StateError('Active account not found.');
      }
      final recurring = await txn.query(
        'recurring_rules',
        columns: ['id'],
        where:
            'is_active = 1 AND (account_id = ? OR destination_account_id = ?)',
        whereArgs: [id, id],
        limit: 1,
      );
      if (recurring.isNotEmpty) {
        throw StateError(
          'Pause or delete active recurring reminders using this account before archiving it.',
        );
      }
      await txn.update(
        'accounts',
        {
          'is_archived': 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ? AND is_archived = 0',
        whereArgs: [id],
      );
    });
  }
}

final class CategoryRepository extends _ProfileRepository {
  CategoryRepository(super.profileId, super.database);

  Future<void> create(CategoryRecord category) async {
    ensureOwner();
    final id = category.id.trim();
    final name = category.name.trim();
    if (id.isEmpty) throw ArgumentError('Category ID is required.');
    if (name.isEmpty) throw ArgumentError('Category name is required.');
    if (category.kind != 'income' && category.kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }

    if (category.parentId != null) {
      final parents = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived', 'parent_id'],
        where: 'id = ?',
        whereArgs: [category.parentId],
        limit: 1,
      );
      if (parents.isEmpty ||
          parents.first['is_archived'] == 1 ||
          parents.first['kind'] != category.kind ||
          parents.first['parent_id'] != null) {
        throw StateError(
            'Subcategory parent must be an active top-level category of the same type.');
      }
    }

    // Avoid duplicate active names within the same category tree. Compare
    // case-insensitively and trim input so UI and repository enforce one rule.
    final sameName = await database.query(
      'categories',
      columns: ['id', 'parent_id'],
      where: 'kind = ? AND is_archived = 0 AND name = ? COLLATE NOCASE',
      whereArgs: [category.kind, name],
    );
    if (sameName.any((row) => row['parent_id'] == category.parentId)) {
      throw StateError('An active category with this name already exists here.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('categories', {
      'id': id,
      'name': name,
      'kind': category.kind,
      'parent_id': category.parentId,
      'icon_code_point': category.iconCodePoint,
      'color_argb': category.colorArgb,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> listAll({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'categories',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'kind, parent_id, name COLLATE NOCASE',
    );
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name is required.');
    await database.update(
      'categories',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    final children = await database.query(
      'categories',
      columns: ['id'],
      where: 'parent_id = ? AND is_archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (children.isNotEmpty) {
      throw StateError('Archive or move the subcategories first.');
    }
    final used = await database.query(
      'money_transactions',
      columns: ['id'],
      where: 'category_id = ? AND is_deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (used.isNotEmpty) {
      throw StateError(
          'This category is used by transactions. Keep it for history instead of archiving it.');
    }
    final recurring = await database.query(
      'recurring_rules',
      columns: ['id'],
      where: 'category_id = ? AND is_active = 1',
      whereArgs: [id],
      limit: 1,
    );
    if (recurring.isNotEmpty) {
      throw StateError(
        'Pause or delete active recurring reminders using this category before archiving it.',
      );
    }
    await database.update(
      'categories',
      {
        'is_archived': 1,
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list(String kind) {
    ensureOwner();
    if (kind != 'income' && kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }
    return database.query(
      'categories',
      where: 'kind = ? AND is_archived = 0',
      whereArgs: [kind],
      orderBy: 'parent_id, name COLLATE NOCASE',
    );
  }
}

final class BudgetRepository extends _ProfileRepository {
  BudgetRepository(super.profileId, super.database);

  Future<void> create({
    required String id,
    required String name,
    required String periodType,
    required String periodStart,
    required String periodEnd,
    required int amountMinor,
    String currencyCode = 'INR',
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(currencyCode, 'currencyCode',
          'Expected a three-letter uppercase currency code.');
    }
    if (!{'weekly', 'monthly', 'yearly'}.contains(periodType)) {
      throw ArgumentError('Unsupported budget period.');
    }
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (periodEnd.compareTo(periodStart) <= 0) {
      throw ArgumentError('Budget end must be after its start.');
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('budgets', {
      'id': id,
      'name': name.trim(),
      'period_type': periodType,
      'period_start': periodStart,
      'period_end': periodEnd,
      'amount_minor': amountMinor,
      'currency_code': currencyCode,
      'category_id': categoryId,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'budgets',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'period_start DESC, name COLLATE NOCASE ASC',
    );
  }

  Future<int> spentMinor(Map<String, Object?> budget) async {
    ensureOwner();
    final categoryId = budget['category_id'] as String?;
    final rows = await database.rawQuery("""
      SELECT COALESCE(SUM(amount_minor), 0) AS spent_minor
      FROM money_transactions
      WHERE is_deleted = 0
        AND kind = 'expense'
        AND currency_code = ?
        AND occurred_at >= ?
        AND occurred_at < ?
        AND (? IS NULL OR category_id = ?)
    """, [
      (budget['currency_code'] as String?) ?? 'INR',
      budget['period_start'],
      budget['period_end'],
      categoryId,
      categoryId,
    ]);
    return (rows.first['spent_minor'] as num).toInt();
  }

  Future<void> updateDetails({
    required String id,
    required String name,
    required int amountMinor,
    String? currencyCode,
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (currencyCode != null && !RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Expected a three-letter uppercase currency code.',
      );
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final values = <String, Object?>{
      'name': name.trim(),
      'amount_minor': amountMinor,
      'category_id': categoryId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (currencyCode != null) values['currency_code'] = currencyCode;
    final changed = await database.update(
      'budgets',
      values,
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw StateError('Budget was not found or is archived.');
    }
  }

  Future<void> setArchived(String id, bool archived) async {
    ensureOwner();
    await database.update(
      'budgets',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) => setArchived(id, true);
}

final class TransactionRepository extends _ProfileRepository {
  TransactionRepository(super.profileId, super.database);

  /// Ledger settlement finance rows are controlled by LedgerRepository.
  /// Generic transaction edits/deletes would otherwise desynchronize the
  /// settlement amount, account movement, or reversal lifecycle.
  Future<void> _ensureNotLedgerSettlementLinked(
    ProfileDatabaseHandle executor,
    String transactionId,
  ) async {
    final links = await executor.rawQuery('''
      SELECT s.id
      FROM ledger_settlements s
      LEFT JOIN money_transactions reversal
        ON reversal.reference_code = 'ledger-reversal:' || s.id
      WHERE s.transaction_id = ? OR reversal.id = ?
      LIMIT 1
    ''', [transactionId, transactionId]);
    if (links.isNotEmpty) {
      throw StateError(
        'This transaction belongs to a ledger settlement. Edit or reverse it from Ledger.',
      );
    }
  }

  Future<void> create(MoneyTransactionRecord transaction) async {
    await createMany([transaction]);
  }

  /// Inserts a group of transactions atomically. If any row fails validation,
  /// uniqueness, foreign-key, or audit-event insertion, the database rolls
  /// back the entire batch. Importers should use this instead of repeated
  /// [create] calls when partial imports would be misleading.
  void _validateTransactionShape(MoneyTransactionRecord transaction) {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }
  }

  Future<void> createMany(
    List<MoneyTransactionRecord> transactions, {
    Map<String, Object?>? importSummary,
  }) async {
    ensureOwner();
    if (transactions.isEmpty) return;
    if (transactions.length > 5000) {
      throw ArgumentError('A transaction batch cannot exceed 5,000 rows.');
    }

    // Reject malformed transaction shapes before opening a database
    // transaction. Account/category existence and uniqueness remain checked
    // inside the transaction to avoid races between validation and insert.
    for (final transaction in transactions) {
      _validateTransactionShape(transaction);
    }

    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final createdAt = DateTime.now().toUtc();
      for (final transaction in transactions) {
        await _insertValidated(txn, transaction, createdAt);
      }
      if (importSummary != null) {
        final batchId = (importSummary['batch_id'] as String?)?.trim();
        if (batchId == null || batchId.isEmpty) {
          throw ArgumentError('Import batch ID is required.');
        }
        await txn.insert('audit_events', {
          'id': 'sms_import_$batchId',
          'entity_type': 'bank_sms_import_batch',
          'entity_id': batchId,
          'action': 'imported',
          'occurred_at': createdAt.toIso8601String(),
          'details_json': jsonEncode(importSummary),
        });
      }
    });
  }

  Future<void> _insertValidated(
    ProfileDatabaseHandle executor,
    MoneyTransactionRecord transaction,
    DateTime createdAt,
  ) async {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    final referenceCode = transaction.referenceCode?.trim();
    if (referenceCode != null && referenceCode.isNotEmpty) {
      final duplicateReference = await executor.rawQuery('''
        SELECT id FROM money_transactions
        WHERE is_deleted = 0 AND UPPER(TRIM(reference_code)) = UPPER(?)
        LIMIT 1
      ''', [referenceCode]);
      if (duplicateReference.isNotEmpty) {
        throw StateError(
            'A transaction with this bank reference already exists.');
      }
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }

    final existingRows = await executor.query(
      'money_transactions',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [transaction.id],
      limit: 1,
    );
    if (existingRows.isNotEmpty) {
      throw StateError('Transaction ID already exists.');
    }

    final sourceRows = await executor.query(
      'accounts',
      columns: ['id', 'currency_code', 'is_archived'],
      where: 'id = ?',
      whereArgs: [transaction.accountId],
      limit: 1,
    );
    if (sourceRows.isEmpty || sourceRows.first['is_archived'] == 1) {
      throw StateError('Source account does not exist or is archived.');
    }
    if (sourceRows.first['currency_code'] != transaction.currencyCode) {
      throw StateError(
          'Transaction currency must match the source account currency.');
    }

    if (transaction.kind == 'transfer') {
      final destinationRows = await executor.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.destinationAccountId],
        limit: 1,
      );
      if (destinationRows.isEmpty ||
          destinationRows.first['is_archived'] == 1) {
        throw StateError('Destination account does not exist or is archived.');
      }
      if (destinationRows.first['currency_code'] != transaction.currencyCode) {
        throw StateError('Transfer accounts must use the same currency.');
      }
    }

    if (transaction.categoryId != null) {
      final categories = await executor.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('Category does not exist or is archived.');
      }
      if (categories.first['kind'] != transaction.kind) {
        throw StateError('Category type does not match transaction type.');
      }
    }

    final createdAtIso = createdAt.toIso8601String();
    await executor.insert('money_transactions', transaction.toMap(createdAt));
    await executor.insert('audit_events', {
      'id': 'txn_${transaction.id}',
      'entity_type': 'transaction',
      'entity_id': transaction.id,
      'action': 'created',
      'occurred_at': createdAtIso,
      'details_json': null,
    });
  }

  Future<List<Map<String, Object?>>> list({
    String? kind,
    String? accountId,
    String? categoryId,
    String? fromUtc,
    String? toUtc,
    int limit = 500,
  }) async {
    ensureOwner();
    final clauses = <String>['is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null) {
      clauses.add('kind = ?');
      args.add(kind);
    }
    if (accountId != null) {
      clauses.add('(account_id = ? OR destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null) {
      clauses.add('category_id = ?');
      args.add(categoryId);
    }
    if (fromUtc != null) {
      clauses.add('occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('occurred_at < ?');
      args.add(toUtc);
    }
    return database.query(
      'money_transactions',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'occurred_at DESC, created_at DESC, id DESC',
      limit: limit.clamp(1, 5000),
    );
  }

  /// Loads one stable page of transaction history using a descending keyset cursor.
  /// The cursor is the final row from the previous page, avoiding OFFSET scans and
  /// preventing duplicates when older pages are appended.
  /// Searches and filters the complete transaction table before paging.
  /// Search spans transaction text, both account names, category, kind,
  /// currency, reference and counterparty fields.
  Future<List<Map<String, Object?>>> searchPage({
    String? kind,
    String? accountId,
    String? categoryId,
    String? currencyCode,
    String? fromUtc,
    String? toUtc,
    int? minAmountMinor,
    int? maxAmountMinor,
    String query = '',
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    final clauses = <String>['t.is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null && kind != 'all') {
      clauses.add('t.kind = ?');
      args.add(kind);
    }
    if (accountId != null && accountId != 'all') {
      clauses.add('(t.account_id = ? OR t.destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null && categoryId != 'all') {
      clauses.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (currencyCode != null && currencyCode != 'all') {
      if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
        throw ArgumentError.value(currencyCode, 'currencyCode',
            'Expected a three-letter uppercase currency code.');
      }
      clauses.add('t.currency_code = ?');
      args.add(currencyCode);
    }
    if ((minAmountMinor != null || maxAmountMinor != null) &&
        (currencyCode == null || currencyCode == 'all')) {
      throw ArgumentError('Amount bounds require one selected currency.');
    }
    if (fromUtc != null) {
      clauses.add('t.occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('t.occurred_at < ?');
      args.add(toUtc);
    }
    if (minAmountMinor != null) {
      clauses.add('t.amount_minor >= ?');
      args.add(minAmountMinor);
    }
    if (maxAmountMinor != null) {
      clauses.add('t.amount_minor <= ?');
      args.add(maxAmountMinor);
    }
    final term = query.trim();
    if (term.isNotEmpty) {
      final pattern = '%${term.toLowerCase()}%';
      clauses.add('''(
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ?
      )''');
      args.addAll(List<Object?>.filled(9, pattern));
    }
    if (hasCursor) {
      clauses.add('''(
        t.occurred_at < ? OR
        (t.occurred_at = ? AND t.created_at < ?) OR
        (t.occurred_at = ? AND t.created_at = ? AND t.id < ?)
      )''');
      args.addAll([
        beforeOccurredAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeId,
      ]);
    }
    args.add(limit);
    return database.rawQuery('''
      SELECT t.*
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE ${clauses.join(' AND ')}
      ORDER BY t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', args);
  }

  Future<List<Map<String, Object?>>> listPage({
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    if (!hasCursor) {
      return database.query(
        'money_transactions',
        where: 'is_deleted = 0',
        orderBy: 'occurred_at DESC, created_at DESC, id DESC',
        limit: limit,
      );
    }
    return database.rawQuery('''
      SELECT * FROM money_transactions
      WHERE is_deleted = 0 AND (
        occurred_at < ? OR
        (occurred_at = ? AND created_at < ?) OR
        (occurred_at = ? AND created_at = ? AND id < ?)
      )
      ORDER BY occurred_at DESC, created_at DESC, id DESC
      LIMIT ?
    ''', [
      beforeOccurredAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeId,
      limit,
    ]);
  }

  /// A transfer is one logical row with source and destination accounts,
  /// so reports must exclude it from income and expense totals.
  Future<Map<String, Map<String, int>>> cashFlowTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT currency_code,
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COUNT(CASE WHEN kind = 'income' THEN 1 END) AS income_count,
        COUNT(CASE WHEN kind = 'expense' THEN 1 END) AS expense_count
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
      GROUP BY currency_code
      ORDER BY currency_code
    ''', [fromUtc, toUtc]);
    return {
      for (final row in rows)
        row['currency_code'] as String: {
          'income_minor': (row['income_minor'] as num).toInt(),
          'expense_minor': (row['expense_minor'] as num).toInt(),
          'income_count': (row['income_count'] as num).toInt(),
          'expense_count': (row['expense_count'] as num).toInt(),
        },
    };
  }

  /// Account-level activity for a date range. Every amount remains in the
  /// account/transaction currency; callers must not combine currency groups.
  Future<List<Map<String, Object?>>> accountActivityTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.name AS account_name,
        a.currency_code AS currency_code,
        COALESCE(SUM(CASE
          WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor,
        COUNT(t.id) AS transaction_count
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id, a.name, a.currency_code
      ORDER BY a.currency_code, a.name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT t.currency_code,
        t.category_id,
        COALESCE(c.name, 'Uncategorised') AS category_name,
        SUM(t.amount_minor) AS expense_minor,
        COUNT(*) AS transaction_count
      FROM money_transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.is_deleted = 0
        AND t.kind = 'expense'
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
      GROUP BY t.currency_code, t.category_id, c.name
      ORDER BY t.currency_code, expense_minor DESC,
        category_name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<Map<String, int>> cashFlowTotals({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN kind = 'transfer' THEN amount_minor ELSE 0 END), 0) AS transfer_minor
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
    ''', [fromUtc, toUtc]);
    return {
      'income_minor': (rows.first['income_minor'] as num).toInt(),
      'expense_minor': (rows.first['expense_minor'] as num).toInt(),
      'transfer_minor': (rows.first['transfer_minor'] as num).toInt(),
    };
  }

  /// Updates all user-editable financial links while preserving transaction kind.
  /// Every account/category reference is revalidated inside the same transaction.
  Future<void> updateFinancialDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
    required String accountId,
    required String? destinationAccountId,
    required String? categoryId,
  }) async {
    ensureOwner();
    if (amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }

    await database.transaction((txn) async {
      final existingRows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final existing = existingRows.first;
      final kind = existing['kind'] as String;
      final currency = existing['currency_code'] as String;

      final sourceRows = await txn.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [accountId],
        limit: 1,
      );
      if (sourceRows.isEmpty ||
          sourceRows.first['is_archived'] == 1 ||
          sourceRows.first['currency_code'] != currency) {
        throw StateError(
            'Select an active source account with matching currency.');
      }

      if (kind == 'transfer') {
        if (destinationAccountId == null ||
            destinationAccountId == accountId ||
            categoryId != null) {
          throw ArgumentError(
              'Transfer requires two different accounts and no category.');
        }
        final destinationRows = await txn.query(
          'accounts',
          columns: ['id', 'currency_code', 'is_archived'],
          where: 'id = ?',
          whereArgs: [destinationAccountId],
          limit: 1,
        );
        if (destinationRows.isEmpty ||
            destinationRows.first['is_archived'] == 1 ||
            destinationRows.first['currency_code'] != currency) {
          throw StateError(
              'Select an active destination account with matching currency.');
        }
      } else {
        if (destinationAccountId != null) {
          throw ArgumentError(
              'Income and expense cannot have a destination account.');
        }
        if (categoryId != null) {
          final categoryRows = await txn.query(
            'categories',
            columns: ['kind', 'is_archived'],
            where: 'id = ?',
            whereArgs: [categoryId],
            limit: 1,
          );
          if (categoryRows.isEmpty ||
              categoryRows.first['is_archived'] == 1 ||
              categoryRows.first['kind'] != kind) {
            throw StateError(
                'Select an active category matching the transaction type.');
          }
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {
          'amount_minor': amountMinor,
          'occurred_at': occurredAt,
          'note': note,
          'account_id': accountId,
          'destination_account_id': destinationAccountId,
          'category_id': categoryId,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('audit_events', {
        'id':
            'txn_${id}_financial_edit_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'financial_details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Updates editable transaction fields without changing its account/category links.
  /// Balance effects are recalculated from the updated row, never cached.
  Future<void> updateDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
  }) async {
    ensureOwner();
    if (amountMinor <= 0)
      throw ArgumentError('Transaction amount must be positive.');
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['is_deleted'] == 1) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'amount_minor': amountMinor,
            'occurred_at': occurredAt,
            'note': note,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_edited_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  Future<List<Map<String, Object?>>> listDeleted({
    int limit = 5000,
    String query = '',
  }) async {
    ensureOwner();
    final term = query.trim().toLowerCase();
    final pattern = '%$term%';
    return database.rawQuery('''
      SELECT t.*,
        (
          SELECT MAX(a.occurred_at)
          FROM audit_events a
          WHERE a.entity_type = 'transaction'
            AND a.entity_id = t.id
            AND a.action = 'soft_deleted'
        ) AS deleted_at
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE t.is_deleted = 1 AND (
        ? = '' OR
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ?
      )
      ORDER BY COALESCE(deleted_at, t.updated_at) DESC,
        t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', [
      term,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      limit.clamp(1, 5000),
    ]);
  }

  Future<void> restore(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] != 1) {
        throw StateError('Transaction is not in Bin.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'is_deleted': 0,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_restored_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'restored',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Assigns one active category to a compatible group of transactions.
  /// The whole update is rolled back if any row is invalid or ledger-controlled.
  Future<int> updateCategoryMany({
    required List<String> ids,
    required String categoryId,
  }) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError(
          'A bulk category update cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final categories = await txn.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('The selected category is unavailable.');
      }
      final categoryKind = categories.first['kind'] as String;
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'kind', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty || rows.first['is_deleted'] == 1) {
          throw StateError('A selected transaction is no longer active.');
        }
        if (rows.first['kind'] != categoryKind || categoryKind == 'transfer') {
          throw StateError(
              'The category does not match every selected transaction.');
        }
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'category_id': categoryId, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_category_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'category_updated',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  /// Creates a copy of an active, non-ledger transaction. Bank reference codes
  /// are intentionally not copied because they identify the original payment.
  Future<void> duplicate({
    required String originalId,
    required String newId,
  }) async {
    ensureOwner();
    if (newId.trim().isEmpty)
      throw ArgumentError('New transaction ID is required.');
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [originalId],
        limit: 1,
      );
      if (rows.isEmpty)
        throw StateError('The original transaction is unavailable.');
      await _ensureNotLedgerSettlementLinked(txn, originalId);
      final row = rows.first;
      final copy = MoneyTransactionRecord(
        id: newId,
        kind: row['kind'] as String,
        amountMinor: (row['amount_minor'] as num).toInt(),
        currencyCode: row['currency_code'] as String,
        occurredAt: row['occurred_at'] as String,
        accountId: row['account_id'] as String,
        categoryId: row['category_id'] as String?,
        destinationAccountId: row['destination_account_id'] as String?,
        note: row['note'] as String?,
        counterpartyName: row['counterparty_name'] as String?,
        referenceCode: null,
      );
      await _insertValidated(txn, copy, DateTime.now().toUtc());
      await txn.insert('audit_events', {
        'id': 'txn_${newId}_duplicated',
        'entity_type': 'transaction',
        'entity_id': newId,
        'action': 'duplicated',
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
        'details_json': jsonEncode({'source_transaction_id': originalId}),
      });
    });
  }

  /// Moves a selected group of active transactions to Bin atomically.
  /// If any item is ledger-settlement-linked, the whole batch is rejected.
  Future<int> softDeleteMany(List<String> ids) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError('A bulk delete cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty)
          throw StateError('A selected transaction no longer exists.');
        if (rows.first['is_deleted'] == 1) continue;
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'is_deleted': 1, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'soft_deleted',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  Future<void> softDelete(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] == 1) return;
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {'is_deleted': 1, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      final auditId =
          'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}';
      await txn.insert('audit_events', {
        'id': auditId,
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'soft_deleted',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }
}

/// Profile-scoped bank-SMS import attempt history. Successful rows are
/// committed atomically with their transactions; failed rows contain only
/// aggregate counts and a generic failure code, never SMS or financial data.
final class BankSmsImportHistoryRepository extends _ProfileRepository {
  BankSmsImportHistoryRepository(super.profileId, super.database);

  Future<void> recordFailure({
    required String batchId,
    required int detectedCount,
    required int selectedCount,
    required int duplicateCount,
    required int invalidCount,
  }) async {
    ensureOwner();
    if (batchId.trim().isEmpty ||
        [detectedCount, selectedCount, duplicateCount, invalidCount]
            .any((value) => value < 0)) {
      throw ArgumentError('Invalid SMS import failure summary.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      await txn.insert('audit_events', {
        'id': 'sms_import_failed_$batchId',
        'entity_type': 'bank_sms_import_batch',
        'entity_id': batchId,
        'action': 'failed',
        'occurred_at': now,
        // Metadata-only by design. Do not add SMS bodies or financial fields.
        'details_json': jsonEncode({
          'detected_count': detectedCount,
          'selected_count': selectedCount,
          'duplicate_count': duplicateCount,
          'invalid_count': invalidCount,
          'failure_code': 'atomic_batch_save_failed',
        }),
      });
    });
  }

  Future<List<Map<String, Object?>>> list({int limit = 20}) async {
    ensureOwner();
    if (limit < 1 || limit > 100) {
      throw ArgumentError('History limit must be between 1 and 100.');
    }
    return database.query(
      'audit_events',
      columns: ['id', 'entity_id', 'action', 'occurred_at', 'details_json'],
      where: "entity_type = ? AND action IN (?, ?)",
      whereArgs: ['bank_sms_import_batch', 'imported', 'failed'],
      orderBy: 'occurred_at DESC, id DESC',
      limit: limit,
    );
  }
}
).hasMatch(account.currencyCode)) {
      throw ArgumentError.value(
        account.currencyCode,
        'currencyCode',
        'Currency code must be exactly three uppercase ASCII letters.',
      );
    }
    final last4 = _normalizeLast4(account.accountLast4);
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('accounts', {
      'id': id,
      'name': name,
      'account_type': account.type,
      'account_last4': last4,
      'currency_code': account.currencyCode,
      'opening_balance_minor': account.openingBalanceMinor,
      'created_at': now,
      'updated_at': now,
    });
  }

  String? _normalizeLast4(String? value) {
    final clean = value?.trim();
    if (clean == null || clean.isEmpty) return null;
    if (!RegExp(r'^\d{4}$').hasMatch(clean)) {
      throw ArgumentError(
          'Bank account suffix must contain exactly four digits.');
    }
    return clean;
  }

  Future<void> updateAccountLast4(String id, String? last4) async {
    ensureOwner();
    await database.update(
      'accounts',
      {
        'account_last4': _normalizeLast4(last4),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'accounts',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'name COLLATE NOCASE ASC',
    );
  }

  Future<AccountBalance> balance(String accountId) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.id = ?
      GROUP BY a.id
    ''', [accountId]);
    if (rows.isEmpty) throw StateError('Account not found in this profile.');
    final row = rows.first;
    int value(String key) => (row[key] as num).toInt();
    return AccountBalance(
      accountId: row['account_id'] as String,
      currencyCode: row['currency_code'] as String,
      openingBalanceMinor: value('opening_balance_minor'),
      incomeMinor: value('income_minor'),
      expenseMinor: value('expense_minor'),
      transferInMinor: value('transfer_in_minor'),
      transferOutMinor: value('transfer_out_minor'),
    );
  }

  Future<List<AccountBalance>> allBalances() async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id
      ORDER BY a.name COLLATE NOCASE ASC
    ''');
    int value(Map<String, Object?> row, String key) =>
        (row[key] as num).toInt();
    return rows
        .map((row) => AccountBalance(
              accountId: row['account_id'] as String,
              currencyCode: row['currency_code'] as String,
              openingBalanceMinor: value(row, 'opening_balance_minor'),
              incomeMinor: value(row, 'income_minor'),
              expenseMinor: value(row, 'expense_minor'),
              transferInMinor: value(row, 'transfer_in_minor'),
              transferOutMinor: value(row, 'transfer_out_minor'),
            ))
        .toList();
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Account name is required.');
    await database.update(
      'accounts',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final accounts = await txn.query(
        'accounts',
        columns: ['id', 'is_archived'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (accounts.isEmpty || accounts.first['is_archived'] == 1) {
        throw StateError('Active account not found.');
      }
      final recurring = await txn.query(
        'recurring_rules',
        columns: ['id'],
        where:
            'is_active = 1 AND (account_id = ? OR destination_account_id = ?)',
        whereArgs: [id, id],
        limit: 1,
      );
      if (recurring.isNotEmpty) {
        throw StateError(
          'Pause or delete active recurring reminders using this account before archiving it.',
        );
      }
      await txn.update(
        'accounts',
        {
          'is_archived': 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ? AND is_archived = 0',
        whereArgs: [id],
      );
    });
  }
}

final class CategoryRepository extends _ProfileRepository {
  CategoryRepository(super.profileId, super.database);

  Future<void> create(CategoryRecord category) async {
    ensureOwner();
    final id = category.id.trim();
    final name = category.name.trim();
    if (id.isEmpty) throw ArgumentError('Category ID is required.');
    if (name.isEmpty) throw ArgumentError('Category name is required.');
    if (category.kind != 'income' && category.kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }

    if (category.parentId != null) {
      final parents = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived', 'parent_id'],
        where: 'id = ?',
        whereArgs: [category.parentId],
        limit: 1,
      );
      if (parents.isEmpty ||
          parents.first['is_archived'] == 1 ||
          parents.first['kind'] != category.kind ||
          parents.first['parent_id'] != null) {
        throw StateError(
            'Subcategory parent must be an active top-level category of the same type.');
      }
    }

    // Avoid duplicate active names within the same category tree. Compare
    // case-insensitively and trim input so UI and repository enforce one rule.
    final sameName = await database.query(
      'categories',
      columns: ['id', 'parent_id'],
      where: 'kind = ? AND is_archived = 0 AND name = ? COLLATE NOCASE',
      whereArgs: [category.kind, name],
    );
    if (sameName.any((row) => row['parent_id'] == category.parentId)) {
      throw StateError('An active category with this name already exists here.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('categories', {
      'id': id,
      'name': name,
      'kind': category.kind,
      'parent_id': category.parentId,
      'icon_code_point': category.iconCodePoint,
      'color_argb': category.colorArgb,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> listAll({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'categories',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'kind, parent_id, name COLLATE NOCASE',
    );
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name is required.');
    await database.update(
      'categories',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    final children = await database.query(
      'categories',
      columns: ['id'],
      where: 'parent_id = ? AND is_archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (children.isNotEmpty) {
      throw StateError('Archive or move the subcategories first.');
    }
    final used = await database.query(
      'money_transactions',
      columns: ['id'],
      where: 'category_id = ? AND is_deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (used.isNotEmpty) {
      throw StateError(
          'This category is used by transactions. Keep it for history instead of archiving it.');
    }
    final recurring = await database.query(
      'recurring_rules',
      columns: ['id'],
      where: 'category_id = ? AND is_active = 1',
      whereArgs: [id],
      limit: 1,
    );
    if (recurring.isNotEmpty) {
      throw StateError(
        'Pause or delete active recurring reminders using this category before archiving it.',
      );
    }
    await database.update(
      'categories',
      {
        'is_archived': 1,
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list(String kind) {
    ensureOwner();
    if (kind != 'income' && kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }
    return database.query(
      'categories',
      where: 'kind = ? AND is_archived = 0',
      whereArgs: [kind],
      orderBy: 'parent_id, name COLLATE NOCASE',
    );
  }
}

final class BudgetRepository extends _ProfileRepository {
  BudgetRepository(super.profileId, super.database);

  Future<void> create({
    required String id,
    required String name,
    required String periodType,
    required String periodStart,
    required String periodEnd,
    required int amountMinor,
    String currencyCode = 'INR',
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(currencyCode, 'currencyCode',
          'Expected a three-letter uppercase currency code.');
    }
    if (!{'weekly', 'monthly', 'yearly'}.contains(periodType)) {
      throw ArgumentError('Unsupported budget period.');
    }
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (periodEnd.compareTo(periodStart) <= 0) {
      throw ArgumentError('Budget end must be after its start.');
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('budgets', {
      'id': id,
      'name': name.trim(),
      'period_type': periodType,
      'period_start': periodStart,
      'period_end': periodEnd,
      'amount_minor': amountMinor,
      'currency_code': currencyCode,
      'category_id': categoryId,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'budgets',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'period_start DESC, name COLLATE NOCASE ASC',
    );
  }

  Future<int> spentMinor(Map<String, Object?> budget) async {
    ensureOwner();
    final categoryId = budget['category_id'] as String?;
    final rows = await database.rawQuery("""
      SELECT COALESCE(SUM(amount_minor), 0) AS spent_minor
      FROM money_transactions
      WHERE is_deleted = 0
        AND kind = 'expense'
        AND currency_code = ?
        AND occurred_at >= ?
        AND occurred_at < ?
        AND (? IS NULL OR category_id = ?)
    """, [
      (budget['currency_code'] as String?) ?? 'INR',
      budget['period_start'],
      budget['period_end'],
      categoryId,
      categoryId,
    ]);
    return (rows.first['spent_minor'] as num).toInt();
  }

  Future<void> updateDetails({
    required String id,
    required String name,
    required int amountMinor,
    String? currencyCode,
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (currencyCode != null && !RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Expected a three-letter uppercase currency code.',
      );
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final values = <String, Object?>{
      'name': name.trim(),
      'amount_minor': amountMinor,
      'category_id': categoryId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (currencyCode != null) values['currency_code'] = currencyCode;
    final changed = await database.update(
      'budgets',
      values,
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw StateError('Budget was not found or is archived.');
    }
  }

  Future<void> setArchived(String id, bool archived) async {
    ensureOwner();
    await database.update(
      'budgets',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) => setArchived(id, true);
}

final class TransactionRepository extends _ProfileRepository {
  TransactionRepository(super.profileId, super.database);

  /// Ledger settlement finance rows are controlled by LedgerRepository.
  /// Generic transaction edits/deletes would otherwise desynchronize the
  /// settlement amount, account movement, or reversal lifecycle.
  Future<void> _ensureNotLedgerSettlementLinked(
    ProfileDatabaseHandle executor,
    String transactionId,
  ) async {
    final links = await executor.rawQuery('''
      SELECT s.id
      FROM ledger_settlements s
      LEFT JOIN money_transactions reversal
        ON reversal.reference_code = 'ledger-reversal:' || s.id
      WHERE s.transaction_id = ? OR reversal.id = ?
      LIMIT 1
    ''', [transactionId, transactionId]);
    if (links.isNotEmpty) {
      throw StateError(
        'This transaction belongs to a ledger settlement. Edit or reverse it from Ledger.',
      );
    }
  }

  Future<void> create(MoneyTransactionRecord transaction) async {
    await createMany([transaction]);
  }

  /// Inserts a group of transactions atomically. If any row fails validation,
  /// uniqueness, foreign-key, or audit-event insertion, the database rolls
  /// back the entire batch. Importers should use this instead of repeated
  /// [create] calls when partial imports would be misleading.
  void _validateTransactionShape(MoneyTransactionRecord transaction) {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }
  }

  Future<void> createMany(
    List<MoneyTransactionRecord> transactions, {
    Map<String, Object?>? importSummary,
  }) async {
    ensureOwner();
    if (transactions.isEmpty) return;
    if (transactions.length > 5000) {
      throw ArgumentError('A transaction batch cannot exceed 5,000 rows.');
    }

    // Reject malformed transaction shapes before opening a database
    // transaction. Account/category existence and uniqueness remain checked
    // inside the transaction to avoid races between validation and insert.
    for (final transaction in transactions) {
      _validateTransactionShape(transaction);
    }

    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final createdAt = DateTime.now().toUtc();
      for (final transaction in transactions) {
        await _insertValidated(txn, transaction, createdAt);
      }
      if (importSummary != null) {
        final batchId = (importSummary['batch_id'] as String?)?.trim();
        if (batchId == null || batchId.isEmpty) {
          throw ArgumentError('Import batch ID is required.');
        }
        await txn.insert('audit_events', {
          'id': 'sms_import_$batchId',
          'entity_type': 'bank_sms_import_batch',
          'entity_id': batchId,
          'action': 'imported',
          'occurred_at': createdAt.toIso8601String(),
          'details_json': jsonEncode(importSummary),
        });
      }
    });
  }

  Future<void> _insertValidated(
    ProfileDatabaseHandle executor,
    MoneyTransactionRecord transaction,
    DateTime createdAt,
  ) async {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    final referenceCode = transaction.referenceCode?.trim();
    if (referenceCode != null && referenceCode.isNotEmpty) {
      final duplicateReference = await executor.rawQuery('''
        SELECT id FROM money_transactions
        WHERE is_deleted = 0 AND UPPER(TRIM(reference_code)) = UPPER(?)
        LIMIT 1
      ''', [referenceCode]);
      if (duplicateReference.isNotEmpty) {
        throw StateError(
            'A transaction with this bank reference already exists.');
      }
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }

    final existingRows = await executor.query(
      'money_transactions',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [transaction.id],
      limit: 1,
    );
    if (existingRows.isNotEmpty) {
      throw StateError('Transaction ID already exists.');
    }

    final sourceRows = await executor.query(
      'accounts',
      columns: ['id', 'currency_code', 'is_archived'],
      where: 'id = ?',
      whereArgs: [transaction.accountId],
      limit: 1,
    );
    if (sourceRows.isEmpty || sourceRows.first['is_archived'] == 1) {
      throw StateError('Source account does not exist or is archived.');
    }
    if (sourceRows.first['currency_code'] != transaction.currencyCode) {
      throw StateError(
          'Transaction currency must match the source account currency.');
    }

    if (transaction.kind == 'transfer') {
      final destinationRows = await executor.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.destinationAccountId],
        limit: 1,
      );
      if (destinationRows.isEmpty ||
          destinationRows.first['is_archived'] == 1) {
        throw StateError('Destination account does not exist or is archived.');
      }
      if (destinationRows.first['currency_code'] != transaction.currencyCode) {
        throw StateError('Transfer accounts must use the same currency.');
      }
    }

    if (transaction.categoryId != null) {
      final categories = await executor.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('Category does not exist or is archived.');
      }
      if (categories.first['kind'] != transaction.kind) {
        throw StateError('Category type does not match transaction type.');
      }
    }

    final createdAtIso = createdAt.toIso8601String();
    await executor.insert('money_transactions', transaction.toMap(createdAt));
    await executor.insert('audit_events', {
      'id': 'txn_${transaction.id}',
      'entity_type': 'transaction',
      'entity_id': transaction.id,
      'action': 'created',
      'occurred_at': createdAtIso,
      'details_json': null,
    });
  }

  Future<List<Map<String, Object?>>> list({
    String? kind,
    String? accountId,
    String? categoryId,
    String? fromUtc,
    String? toUtc,
    int limit = 500,
  }) async {
    ensureOwner();
    final clauses = <String>['is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null) {
      clauses.add('kind = ?');
      args.add(kind);
    }
    if (accountId != null) {
      clauses.add('(account_id = ? OR destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null) {
      clauses.add('category_id = ?');
      args.add(categoryId);
    }
    if (fromUtc != null) {
      clauses.add('occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('occurred_at < ?');
      args.add(toUtc);
    }
    return database.query(
      'money_transactions',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'occurred_at DESC, created_at DESC, id DESC',
      limit: limit.clamp(1, 5000),
    );
  }

  /// Loads one stable page of transaction history using a descending keyset cursor.
  /// The cursor is the final row from the previous page, avoiding OFFSET scans and
  /// preventing duplicates when older pages are appended.
  /// Searches and filters the complete transaction table before paging.
  /// Search spans transaction text, both account names, category, kind,
  /// currency, reference and counterparty fields.
  Future<List<Map<String, Object?>>> searchPage({
    String? kind,
    String? accountId,
    String? categoryId,
    String? currencyCode,
    String? fromUtc,
    String? toUtc,
    int? minAmountMinor,
    int? maxAmountMinor,
    String query = '',
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    final clauses = <String>['t.is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null && kind != 'all') {
      clauses.add('t.kind = ?');
      args.add(kind);
    }
    if (accountId != null && accountId != 'all') {
      clauses.add('(t.account_id = ? OR t.destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null && categoryId != 'all') {
      clauses.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (currencyCode != null && currencyCode != 'all') {
      if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
        throw ArgumentError.value(currencyCode, 'currencyCode',
            'Expected a three-letter uppercase currency code.');
      }
      clauses.add('t.currency_code = ?');
      args.add(currencyCode);
    }
    if ((minAmountMinor != null || maxAmountMinor != null) &&
        (currencyCode == null || currencyCode == 'all')) {
      throw ArgumentError('Amount bounds require one selected currency.');
    }
    if (fromUtc != null) {
      clauses.add('t.occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('t.occurred_at < ?');
      args.add(toUtc);
    }
    if (minAmountMinor != null) {
      clauses.add('t.amount_minor >= ?');
      args.add(minAmountMinor);
    }
    if (maxAmountMinor != null) {
      clauses.add('t.amount_minor <= ?');
      args.add(maxAmountMinor);
    }
    final term = query.trim();
    if (term.isNotEmpty) {
      final pattern = '%${term.toLowerCase()}%';
      clauses.add('''(
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ?
      )''');
      args.addAll(List<Object?>.filled(9, pattern));
    }
    if (hasCursor) {
      clauses.add('''(
        t.occurred_at < ? OR
        (t.occurred_at = ? AND t.created_at < ?) OR
        (t.occurred_at = ? AND t.created_at = ? AND t.id < ?)
      )''');
      args.addAll([
        beforeOccurredAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeId,
      ]);
    }
    args.add(limit);
    return database.rawQuery('''
      SELECT t.*
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE ${clauses.join(' AND ')}
      ORDER BY t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', args);
  }

  Future<List<Map<String, Object?>>> listPage({
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    if (!hasCursor) {
      return database.query(
        'money_transactions',
        where: 'is_deleted = 0',
        orderBy: 'occurred_at DESC, created_at DESC, id DESC',
        limit: limit,
      );
    }
    return database.rawQuery('''
      SELECT * FROM money_transactions
      WHERE is_deleted = 0 AND (
        occurred_at < ? OR
        (occurred_at = ? AND created_at < ?) OR
        (occurred_at = ? AND created_at = ? AND id < ?)
      )
      ORDER BY occurred_at DESC, created_at DESC, id DESC
      LIMIT ?
    ''', [
      beforeOccurredAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeId,
      limit,
    ]);
  }

  /// A transfer is one logical row with source and destination accounts,
  /// so reports must exclude it from income and expense totals.
  Future<Map<String, Map<String, int>>> cashFlowTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT currency_code,
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COUNT(CASE WHEN kind = 'income' THEN 1 END) AS income_count,
        COUNT(CASE WHEN kind = 'expense' THEN 1 END) AS expense_count
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
      GROUP BY currency_code
      ORDER BY currency_code
    ''', [fromUtc, toUtc]);
    return {
      for (final row in rows)
        row['currency_code'] as String: {
          'income_minor': (row['income_minor'] as num).toInt(),
          'expense_minor': (row['expense_minor'] as num).toInt(),
          'income_count': (row['income_count'] as num).toInt(),
          'expense_count': (row['expense_count'] as num).toInt(),
        },
    };
  }

  /// Account-level activity for a date range. Every amount remains in the
  /// account/transaction currency; callers must not combine currency groups.
  Future<List<Map<String, Object?>>> accountActivityTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.name AS account_name,
        a.currency_code AS currency_code,
        COALESCE(SUM(CASE
          WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor,
        COUNT(t.id) AS transaction_count
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id, a.name, a.currency_code
      ORDER BY a.currency_code, a.name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT t.currency_code,
        t.category_id,
        COALESCE(c.name, 'Uncategorised') AS category_name,
        SUM(t.amount_minor) AS expense_minor,
        COUNT(*) AS transaction_count
      FROM money_transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.is_deleted = 0
        AND t.kind = 'expense'
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
      GROUP BY t.currency_code, t.category_id, c.name
      ORDER BY t.currency_code, expense_minor DESC,
        category_name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<Map<String, int>> cashFlowTotals({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN kind = 'transfer' THEN amount_minor ELSE 0 END), 0) AS transfer_minor
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
    ''', [fromUtc, toUtc]);
    return {
      'income_minor': (rows.first['income_minor'] as num).toInt(),
      'expense_minor': (rows.first['expense_minor'] as num).toInt(),
      'transfer_minor': (rows.first['transfer_minor'] as num).toInt(),
    };
  }

  /// Updates all user-editable financial links while preserving transaction kind.
  /// Every account/category reference is revalidated inside the same transaction.
  Future<void> updateFinancialDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
    required String accountId,
    required String? destinationAccountId,
    required String? categoryId,
  }) async {
    ensureOwner();
    if (amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }

    await database.transaction((txn) async {
      final existingRows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final existing = existingRows.first;
      final kind = existing['kind'] as String;
      final currency = existing['currency_code'] as String;

      final sourceRows = await txn.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [accountId],
        limit: 1,
      );
      if (sourceRows.isEmpty ||
          sourceRows.first['is_archived'] == 1 ||
          sourceRows.first['currency_code'] != currency) {
        throw StateError(
            'Select an active source account with matching currency.');
      }

      if (kind == 'transfer') {
        if (destinationAccountId == null ||
            destinationAccountId == accountId ||
            categoryId != null) {
          throw ArgumentError(
              'Transfer requires two different accounts and no category.');
        }
        final destinationRows = await txn.query(
          'accounts',
          columns: ['id', 'currency_code', 'is_archived'],
          where: 'id = ?',
          whereArgs: [destinationAccountId],
          limit: 1,
        );
        if (destinationRows.isEmpty ||
            destinationRows.first['is_archived'] == 1 ||
            destinationRows.first['currency_code'] != currency) {
          throw StateError(
              'Select an active destination account with matching currency.');
        }
      } else {
        if (destinationAccountId != null) {
          throw ArgumentError(
              'Income and expense cannot have a destination account.');
        }
        if (categoryId != null) {
          final categoryRows = await txn.query(
            'categories',
            columns: ['kind', 'is_archived'],
            where: 'id = ?',
            whereArgs: [categoryId],
            limit: 1,
          );
          if (categoryRows.isEmpty ||
              categoryRows.first['is_archived'] == 1 ||
              categoryRows.first['kind'] != kind) {
            throw StateError(
                'Select an active category matching the transaction type.');
          }
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {
          'amount_minor': amountMinor,
          'occurred_at': occurredAt,
          'note': note,
          'account_id': accountId,
          'destination_account_id': destinationAccountId,
          'category_id': categoryId,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('audit_events', {
        'id':
            'txn_${id}_financial_edit_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'financial_details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Updates editable transaction fields without changing its account/category links.
  /// Balance effects are recalculated from the updated row, never cached.
  Future<void> updateDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
  }) async {
    ensureOwner();
    if (amountMinor <= 0)
      throw ArgumentError('Transaction amount must be positive.');
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['is_deleted'] == 1) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'amount_minor': amountMinor,
            'occurred_at': occurredAt,
            'note': note,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_edited_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  Future<List<Map<String, Object?>>> listDeleted({
    int limit = 5000,
    String query = '',
  }) async {
    ensureOwner();
    final term = query.trim().toLowerCase();
    final pattern = '%$term%';
    return database.rawQuery('''
      SELECT t.*,
        (
          SELECT MAX(a.occurred_at)
          FROM audit_events a
          WHERE a.entity_type = 'transaction'
            AND a.entity_id = t.id
            AND a.action = 'soft_deleted'
        ) AS deleted_at
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE t.is_deleted = 1 AND (
        ? = '' OR
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ?
      )
      ORDER BY COALESCE(deleted_at, t.updated_at) DESC,
        t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', [
      term,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      limit.clamp(1, 5000),
    ]);
  }

  Future<void> restore(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] != 1) {
        throw StateError('Transaction is not in Bin.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'is_deleted': 0,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_restored_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'restored',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Assigns one active category to a compatible group of transactions.
  /// The whole update is rolled back if any row is invalid or ledger-controlled.
  Future<int> updateCategoryMany({
    required List<String> ids,
    required String categoryId,
  }) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError(
          'A bulk category update cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final categories = await txn.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('The selected category is unavailable.');
      }
      final categoryKind = categories.first['kind'] as String;
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'kind', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty || rows.first['is_deleted'] == 1) {
          throw StateError('A selected transaction is no longer active.');
        }
        if (rows.first['kind'] != categoryKind || categoryKind == 'transfer') {
          throw StateError(
              'The category does not match every selected transaction.');
        }
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'category_id': categoryId, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_category_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'category_updated',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  /// Creates a copy of an active, non-ledger transaction. Bank reference codes
  /// are intentionally not copied because they identify the original payment.
  Future<void> duplicate({
    required String originalId,
    required String newId,
  }) async {
    ensureOwner();
    if (newId.trim().isEmpty)
      throw ArgumentError('New transaction ID is required.');
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [originalId],
        limit: 1,
      );
      if (rows.isEmpty)
        throw StateError('The original transaction is unavailable.');
      await _ensureNotLedgerSettlementLinked(txn, originalId);
      final row = rows.first;
      final copy = MoneyTransactionRecord(
        id: newId,
        kind: row['kind'] as String,
        amountMinor: (row['amount_minor'] as num).toInt(),
        currencyCode: row['currency_code'] as String,
        occurredAt: row['occurred_at'] as String,
        accountId: row['account_id'] as String,
        categoryId: row['category_id'] as String?,
        destinationAccountId: row['destination_account_id'] as String?,
        note: row['note'] as String?,
        counterpartyName: row['counterparty_name'] as String?,
        referenceCode: null,
      );
      await _insertValidated(txn, copy, DateTime.now().toUtc());
      await txn.insert('audit_events', {
        'id': 'txn_${newId}_duplicated',
        'entity_type': 'transaction',
        'entity_id': newId,
        'action': 'duplicated',
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
        'details_json': jsonEncode({'source_transaction_id': originalId}),
      });
    });
  }

  /// Moves a selected group of active transactions to Bin atomically.
  /// If any item is ledger-settlement-linked, the whole batch is rejected.
  Future<int> softDeleteMany(List<String> ids) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError('A bulk delete cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty)
          throw StateError('A selected transaction no longer exists.');
        if (rows.first['is_deleted'] == 1) continue;
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'is_deleted': 1, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'soft_deleted',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  Future<void> softDelete(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] == 1) return;
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {'is_deleted': 1, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      final auditId =
          'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}';
      await txn.insert('audit_events', {
        'id': auditId,
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'soft_deleted',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }
}

/// Profile-scoped bank-SMS import attempt history. Successful rows are
/// committed atomically with their transactions; failed rows contain only
/// aggregate counts and a generic failure code, never SMS or financial data.
final class BankSmsImportHistoryRepository extends _ProfileRepository {
  BankSmsImportHistoryRepository(super.profileId, super.database);

  Future<void> recordFailure({
    required String batchId,
    required int detectedCount,
    required int selectedCount,
    required int duplicateCount,
    required int invalidCount,
  }) async {
    ensureOwner();
    if (batchId.trim().isEmpty ||
        [detectedCount, selectedCount, duplicateCount, invalidCount]
            .any((value) => value < 0)) {
      throw ArgumentError('Invalid SMS import failure summary.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      await txn.insert('audit_events', {
        'id': 'sms_import_failed_$batchId',
        'entity_type': 'bank_sms_import_batch',
        'entity_id': batchId,
        'action': 'failed',
        'occurred_at': now,
        // Metadata-only by design. Do not add SMS bodies or financial fields.
        'details_json': jsonEncode({
          'detected_count': detectedCount,
          'selected_count': selectedCount,
          'duplicate_count': duplicateCount,
          'invalid_count': invalidCount,
          'failure_code': 'atomic_batch_save_failed',
        }),
      });
    });
  }

  Future<List<Map<String, Object?>>> list({int limit = 20}) async {
    ensureOwner();
    if (limit < 1 || limit > 100) {
      throw ArgumentError('History limit must be between 1 and 100.');
    }
    return database.query(
      'audit_events',
      columns: ['id', 'entity_id', 'action', 'occurred_at', 'details_json'],
      where: "entity_type = ? AND action IN (?, ?)",
      whereArgs: ['bank_sms_import_batch', 'imported', 'failed'],
      orderBy: 'occurred_at DESC, id DESC',
      limit: limit,
    );
  }
}
).hasMatch(account.currencyCode)) {
      throw ArgumentError.value(
        account.currencyCode,
        'currencyCode',
        'Currency code must be exactly three uppercase ASCII letters.',
      );
    }
    final normalizedLast4 = _normalizeLast4(account.accountLast4);
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('accounts', {
      'id': id,
      'name': name,
      'account_type': account.type,
      'account_last4': normalizedLast4,
      'currency_code': account.currencyCode,
      'opening_balance_minor': account.openingBalanceMinor,
      'created_at': now,
      'updated_at': now,
    });
  }

  String? _normalizeLast4(String? value) {
    final clean = value?.trim();
    if (clean == null || clean.isEmpty) return null;
    if (!RegExp(r'^\d{4}$').hasMatch(clean)) {
      throw ArgumentError(
          'Bank account suffix must contain exactly four digits.');
    }
    return clean;
  }

  Future<void> updateAccountLast4(String id, String? last4) async {
    ensureOwner();
    await database.update(
      'accounts',
      {
        'account_last4': _normalizeLast4(last4),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'accounts',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'name COLLATE NOCASE ASC',
    );
  }

  Future<AccountBalance> balance(String accountId) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.id = ?
      GROUP BY a.id
    ''', [accountId]);
    if (rows.isEmpty) throw StateError('Account not found in this profile.');
    final row = rows.first;
    int value(String key) => (row[key] as num).toInt();
    return AccountBalance(
      accountId: row['account_id'] as String,
      currencyCode: row['currency_code'] as String,
      openingBalanceMinor: value('opening_balance_minor'),
      incomeMinor: value('income_minor'),
      expenseMinor: value('expense_minor'),
      transferInMinor: value('transfer_in_minor'),
      transferOutMinor: value('transfer_out_minor'),
    );
  }

  Future<List<AccountBalance>> allBalances() async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id
      ORDER BY a.name COLLATE NOCASE ASC
    ''');
    int value(Map<String, Object?> row, String key) =>
        (row[key] as num).toInt();
    return rows
        .map((row) => AccountBalance(
              accountId: row['account_id'] as String,
              currencyCode: row['currency_code'] as String,
              openingBalanceMinor: value(row, 'opening_balance_minor'),
              incomeMinor: value(row, 'income_minor'),
              expenseMinor: value(row, 'expense_minor'),
              transferInMinor: value(row, 'transfer_in_minor'),
              transferOutMinor: value(row, 'transfer_out_minor'),
            ))
        .toList();
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Account name is required.');
    await database.update(
      'accounts',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final accounts = await txn.query(
        'accounts',
        columns: ['id', 'is_archived'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (accounts.isEmpty || accounts.first['is_archived'] == 1) {
        throw StateError('Active account not found.');
      }
      final recurring = await txn.query(
        'recurring_rules',
        columns: ['id'],
        where:
            'is_active = 1 AND (account_id = ? OR destination_account_id = ?)',
        whereArgs: [id, id],
        limit: 1,
      );
      if (recurring.isNotEmpty) {
        throw StateError(
          'Pause or delete active recurring reminders using this account before archiving it.',
        );
      }
      await txn.update(
        'accounts',
        {
          'is_archived': 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ? AND is_archived = 0',
        whereArgs: [id],
      );
    });
  }
}

final class CategoryRepository extends _ProfileRepository {
  CategoryRepository(super.profileId, super.database);

  Future<void> create(CategoryRecord category) async {
    ensureOwner();
    final id = category.id.trim();
    final name = category.name.trim();
    if (id.isEmpty) throw ArgumentError('Category ID is required.');
    if (name.isEmpty) throw ArgumentError('Category name is required.');
    if (category.kind != 'income' && category.kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }

    if (category.parentId != null) {
      final parents = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived', 'parent_id'],
        where: 'id = ?',
        whereArgs: [category.parentId],
        limit: 1,
      );
      if (parents.isEmpty ||
          parents.first['is_archived'] == 1 ||
          parents.first['kind'] != category.kind ||
          parents.first['parent_id'] != null) {
        throw StateError(
            'Subcategory parent must be an active top-level category of the same type.');
      }
    }

    // Avoid duplicate active names within the same category tree. Compare
    // case-insensitively and trim input so UI and repository enforce one rule.
    final sameName = await database.query(
      'categories',
      columns: ['id', 'parent_id'],
      where: 'kind = ? AND is_archived = 0 AND name = ? COLLATE NOCASE',
      whereArgs: [category.kind, name],
    );
    if (sameName.any((row) => row['parent_id'] == category.parentId)) {
      throw StateError('An active category with this name already exists here.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('categories', {
      'id': id,
      'name': name,
      'kind': category.kind,
      'parent_id': category.parentId,
      'icon_code_point': category.iconCodePoint,
      'color_argb': category.colorArgb,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> listAll({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'categories',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'kind, parent_id, name COLLATE NOCASE',
    );
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name is required.');
    await database.update(
      'categories',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    final children = await database.query(
      'categories',
      columns: ['id'],
      where: 'parent_id = ? AND is_archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (children.isNotEmpty) {
      throw StateError('Archive or move the subcategories first.');
    }
    final used = await database.query(
      'money_transactions',
      columns: ['id'],
      where: 'category_id = ? AND is_deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (used.isNotEmpty) {
      throw StateError(
          'This category is used by transactions. Keep it for history instead of archiving it.');
    }
    final recurring = await database.query(
      'recurring_rules',
      columns: ['id'],
      where: 'category_id = ? AND is_active = 1',
      whereArgs: [id],
      limit: 1,
    );
    if (recurring.isNotEmpty) {
      throw StateError(
        'Pause or delete active recurring reminders using this category before archiving it.',
      );
    }
    await database.update(
      'categories',
      {
        'is_archived': 1,
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list(String kind) {
    ensureOwner();
    if (kind != 'income' && kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }
    return database.query(
      'categories',
      where: 'kind = ? AND is_archived = 0',
      whereArgs: [kind],
      orderBy: 'parent_id, name COLLATE NOCASE',
    );
  }
}

final class BudgetRepository extends _ProfileRepository {
  BudgetRepository(super.profileId, super.database);

  Future<void> create({
    required String id,
    required String name,
    required String periodType,
    required String periodStart,
    required String periodEnd,
    required int amountMinor,
    String currencyCode = 'INR',
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(currencyCode, 'currencyCode',
          'Expected a three-letter uppercase currency code.');
    }
    if (!{'weekly', 'monthly', 'yearly'}.contains(periodType)) {
      throw ArgumentError('Unsupported budget period.');
    }
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (periodEnd.compareTo(periodStart) <= 0) {
      throw ArgumentError('Budget end must be after its start.');
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('budgets', {
      'id': id,
      'name': name.trim(),
      'period_type': periodType,
      'period_start': periodStart,
      'period_end': periodEnd,
      'amount_minor': amountMinor,
      'currency_code': currencyCode,
      'category_id': categoryId,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'budgets',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'period_start DESC, name COLLATE NOCASE ASC',
    );
  }

  Future<int> spentMinor(Map<String, Object?> budget) async {
    ensureOwner();
    final categoryId = budget['category_id'] as String?;
    final rows = await database.rawQuery("""
      SELECT COALESCE(SUM(amount_minor), 0) AS spent_minor
      FROM money_transactions
      WHERE is_deleted = 0
        AND kind = 'expense'
        AND currency_code = ?
        AND occurred_at >= ?
        AND occurred_at < ?
        AND (? IS NULL OR category_id = ?)
    """, [
      (budget['currency_code'] as String?) ?? 'INR',
      budget['period_start'],
      budget['period_end'],
      categoryId,
      categoryId,
    ]);
    return (rows.first['spent_minor'] as num).toInt();
  }

  Future<void> updateDetails({
    required String id,
    required String name,
    required int amountMinor,
    String? currencyCode,
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (currencyCode != null && !RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Expected a three-letter uppercase currency code.',
      );
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final values = <String, Object?>{
      'name': name.trim(),
      'amount_minor': amountMinor,
      'category_id': categoryId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (currencyCode != null) values['currency_code'] = currencyCode;
    final changed = await database.update(
      'budgets',
      values,
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw StateError('Budget was not found or is archived.');
    }
  }

  Future<void> setArchived(String id, bool archived) async {
    ensureOwner();
    await database.update(
      'budgets',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) => setArchived(id, true);
}

final class TransactionRepository extends _ProfileRepository {
  TransactionRepository(super.profileId, super.database);

  /// Ledger settlement finance rows are controlled by LedgerRepository.
  /// Generic transaction edits/deletes would otherwise desynchronize the
  /// settlement amount, account movement, or reversal lifecycle.
  Future<void> _ensureNotLedgerSettlementLinked(
    ProfileDatabaseHandle executor,
    String transactionId,
  ) async {
    final links = await executor.rawQuery('''
      SELECT s.id
      FROM ledger_settlements s
      LEFT JOIN money_transactions reversal
        ON reversal.reference_code = 'ledger-reversal:' || s.id
      WHERE s.transaction_id = ? OR reversal.id = ?
      LIMIT 1
    ''', [transactionId, transactionId]);
    if (links.isNotEmpty) {
      throw StateError(
        'This transaction belongs to a ledger settlement. Edit or reverse it from Ledger.',
      );
    }
  }

  Future<void> create(MoneyTransactionRecord transaction) async {
    await createMany([transaction]);
  }

  /// Inserts a group of transactions atomically. If any row fails validation,
  /// uniqueness, foreign-key, or audit-event insertion, the database rolls
  /// back the entire batch. Importers should use this instead of repeated
  /// [create] calls when partial imports would be misleading.
  void _validateTransactionShape(MoneyTransactionRecord transaction) {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }
  }

  Future<void> createMany(
    List<MoneyTransactionRecord> transactions, {
    Map<String, Object?>? importSummary,
  }) async {
    ensureOwner();
    if (transactions.isEmpty) return;
    if (transactions.length > 5000) {
      throw ArgumentError('A transaction batch cannot exceed 5,000 rows.');
    }

    // Reject malformed transaction shapes before opening a database
    // transaction. Account/category existence and uniqueness remain checked
    // inside the transaction to avoid races between validation and insert.
    for (final transaction in transactions) {
      _validateTransactionShape(transaction);
    }

    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final createdAt = DateTime.now().toUtc();
      for (final transaction in transactions) {
        await _insertValidated(txn, transaction, createdAt);
      }
      if (importSummary != null) {
        final batchId = (importSummary['batch_id'] as String?)?.trim();
        if (batchId == null || batchId.isEmpty) {
          throw ArgumentError('Import batch ID is required.');
        }
        await txn.insert('audit_events', {
          'id': 'sms_import_$batchId',
          'entity_type': 'bank_sms_import_batch',
          'entity_id': batchId,
          'action': 'imported',
          'occurred_at': createdAt.toIso8601String(),
          'details_json': jsonEncode(importSummary),
        });
      }
    });
  }

  Future<void> _insertValidated(
    ProfileDatabaseHandle executor,
    MoneyTransactionRecord transaction,
    DateTime createdAt,
  ) async {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    final referenceCode = transaction.referenceCode?.trim();
    if (referenceCode != null && referenceCode.isNotEmpty) {
      final duplicateReference = await executor.rawQuery('''
        SELECT id FROM money_transactions
        WHERE is_deleted = 0 AND UPPER(TRIM(reference_code)) = UPPER(?)
        LIMIT 1
      ''', [referenceCode]);
      if (duplicateReference.isNotEmpty) {
        throw StateError(
            'A transaction with this bank reference already exists.');
      }
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }

    final existingRows = await executor.query(
      'money_transactions',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [transaction.id],
      limit: 1,
    );
    if (existingRows.isNotEmpty) {
      throw StateError('Transaction ID already exists.');
    }

    final sourceRows = await executor.query(
      'accounts',
      columns: ['id', 'currency_code', 'is_archived'],
      where: 'id = ?',
      whereArgs: [transaction.accountId],
      limit: 1,
    );
    if (sourceRows.isEmpty || sourceRows.first['is_archived'] == 1) {
      throw StateError('Source account does not exist or is archived.');
    }
    if (sourceRows.first['currency_code'] != transaction.currencyCode) {
      throw StateError(
          'Transaction currency must match the source account currency.');
    }

    if (transaction.kind == 'transfer') {
      final destinationRows = await executor.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.destinationAccountId],
        limit: 1,
      );
      if (destinationRows.isEmpty ||
          destinationRows.first['is_archived'] == 1) {
        throw StateError('Destination account does not exist or is archived.');
      }
      if (destinationRows.first['currency_code'] != transaction.currencyCode) {
        throw StateError('Transfer accounts must use the same currency.');
      }
    }

    if (transaction.categoryId != null) {
      final categories = await executor.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('Category does not exist or is archived.');
      }
      if (categories.first['kind'] != transaction.kind) {
        throw StateError('Category type does not match transaction type.');
      }
    }

    final createdAtIso = createdAt.toIso8601String();
    await executor.insert('money_transactions', transaction.toMap(createdAt));
    await executor.insert('audit_events', {
      'id': 'txn_${transaction.id}',
      'entity_type': 'transaction',
      'entity_id': transaction.id,
      'action': 'created',
      'occurred_at': createdAtIso,
      'details_json': null,
    });
  }

  Future<List<Map<String, Object?>>> list({
    String? kind,
    String? accountId,
    String? categoryId,
    String? fromUtc,
    String? toUtc,
    int limit = 500,
  }) async {
    ensureOwner();
    final clauses = <String>['is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null) {
      clauses.add('kind = ?');
      args.add(kind);
    }
    if (accountId != null) {
      clauses.add('(account_id = ? OR destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null) {
      clauses.add('category_id = ?');
      args.add(categoryId);
    }
    if (fromUtc != null) {
      clauses.add('occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('occurred_at < ?');
      args.add(toUtc);
    }
    return database.query(
      'money_transactions',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'occurred_at DESC, created_at DESC, id DESC',
      limit: limit.clamp(1, 5000),
    );
  }

  /// Loads one stable page of transaction history using a descending keyset cursor.
  /// The cursor is the final row from the previous page, avoiding OFFSET scans and
  /// preventing duplicates when older pages are appended.
  /// Searches and filters the complete transaction table before paging.
  /// Search spans transaction text, both account names, category, kind,
  /// currency, reference and counterparty fields.
  Future<List<Map<String, Object?>>> searchPage({
    String? kind,
    String? accountId,
    String? categoryId,
    String? currencyCode,
    String? fromUtc,
    String? toUtc,
    int? minAmountMinor,
    int? maxAmountMinor,
    String query = '',
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    final clauses = <String>['t.is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null && kind != 'all') {
      clauses.add('t.kind = ?');
      args.add(kind);
    }
    if (accountId != null && accountId != 'all') {
      clauses.add('(t.account_id = ? OR t.destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null && categoryId != 'all') {
      clauses.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (currencyCode != null && currencyCode != 'all') {
      if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
        throw ArgumentError.value(currencyCode, 'currencyCode',
            'Expected a three-letter uppercase currency code.');
      }
      clauses.add('t.currency_code = ?');
      args.add(currencyCode);
    }
    if ((minAmountMinor != null || maxAmountMinor != null) &&
        (currencyCode == null || currencyCode == 'all')) {
      throw ArgumentError('Amount bounds require one selected currency.');
    }
    if (fromUtc != null) {
      clauses.add('t.occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('t.occurred_at < ?');
      args.add(toUtc);
    }
    if (minAmountMinor != null) {
      clauses.add('t.amount_minor >= ?');
      args.add(minAmountMinor);
    }
    if (maxAmountMinor != null) {
      clauses.add('t.amount_minor <= ?');
      args.add(maxAmountMinor);
    }
    final term = query.trim();
    if (term.isNotEmpty) {
      final pattern = '%${term.toLowerCase()}%';
      clauses.add('''(
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ?
      )''');
      args.addAll(List<Object?>.filled(9, pattern));
    }
    if (hasCursor) {
      clauses.add('''(
        t.occurred_at < ? OR
        (t.occurred_at = ? AND t.created_at < ?) OR
        (t.occurred_at = ? AND t.created_at = ? AND t.id < ?)
      )''');
      args.addAll([
        beforeOccurredAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeId,
      ]);
    }
    args.add(limit);
    return database.rawQuery('''
      SELECT t.*
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE ${clauses.join(' AND ')}
      ORDER BY t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', args);
  }

  Future<List<Map<String, Object?>>> listPage({
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    if (!hasCursor) {
      return database.query(
        'money_transactions',
        where: 'is_deleted = 0',
        orderBy: 'occurred_at DESC, created_at DESC, id DESC',
        limit: limit,
      );
    }
    return database.rawQuery('''
      SELECT * FROM money_transactions
      WHERE is_deleted = 0 AND (
        occurred_at < ? OR
        (occurred_at = ? AND created_at < ?) OR
        (occurred_at = ? AND created_at = ? AND id < ?)
      )
      ORDER BY occurred_at DESC, created_at DESC, id DESC
      LIMIT ?
    ''', [
      beforeOccurredAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeId,
      limit,
    ]);
  }

  /// A transfer is one logical row with source and destination accounts,
  /// so reports must exclude it from income and expense totals.
  Future<Map<String, Map<String, int>>> cashFlowTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT currency_code,
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COUNT(CASE WHEN kind = 'income' THEN 1 END) AS income_count,
        COUNT(CASE WHEN kind = 'expense' THEN 1 END) AS expense_count
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
      GROUP BY currency_code
      ORDER BY currency_code
    ''', [fromUtc, toUtc]);
    return {
      for (final row in rows)
        row['currency_code'] as String: {
          'income_minor': (row['income_minor'] as num).toInt(),
          'expense_minor': (row['expense_minor'] as num).toInt(),
          'income_count': (row['income_count'] as num).toInt(),
          'expense_count': (row['expense_count'] as num).toInt(),
        },
    };
  }

  /// Account-level activity for a date range. Every amount remains in the
  /// account/transaction currency; callers must not combine currency groups.
  Future<List<Map<String, Object?>>> accountActivityTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.name AS account_name,
        a.currency_code AS currency_code,
        COALESCE(SUM(CASE
          WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor,
        COUNT(t.id) AS transaction_count
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id, a.name, a.currency_code
      ORDER BY a.currency_code, a.name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT t.currency_code,
        t.category_id,
        COALESCE(c.name, 'Uncategorised') AS category_name,
        SUM(t.amount_minor) AS expense_minor,
        COUNT(*) AS transaction_count
      FROM money_transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.is_deleted = 0
        AND t.kind = 'expense'
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
      GROUP BY t.currency_code, t.category_id, c.name
      ORDER BY t.currency_code, expense_minor DESC,
        category_name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<Map<String, int>> cashFlowTotals({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN kind = 'transfer' THEN amount_minor ELSE 0 END), 0) AS transfer_minor
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
    ''', [fromUtc, toUtc]);
    return {
      'income_minor': (rows.first['income_minor'] as num).toInt(),
      'expense_minor': (rows.first['expense_minor'] as num).toInt(),
      'transfer_minor': (rows.first['transfer_minor'] as num).toInt(),
    };
  }

  /// Updates all user-editable financial links while preserving transaction kind.
  /// Every account/category reference is revalidated inside the same transaction.
  Future<void> updateFinancialDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
    required String accountId,
    required String? destinationAccountId,
    required String? categoryId,
  }) async {
    ensureOwner();
    if (amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }

    await database.transaction((txn) async {
      final existingRows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final existing = existingRows.first;
      final kind = existing['kind'] as String;
      final currency = existing['currency_code'] as String;

      final sourceRows = await txn.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [accountId],
        limit: 1,
      );
      if (sourceRows.isEmpty ||
          sourceRows.first['is_archived'] == 1 ||
          sourceRows.first['currency_code'] != currency) {
        throw StateError(
            'Select an active source account with matching currency.');
      }

      if (kind == 'transfer') {
        if (destinationAccountId == null ||
            destinationAccountId == accountId ||
            categoryId != null) {
          throw ArgumentError(
              'Transfer requires two different accounts and no category.');
        }
        final destinationRows = await txn.query(
          'accounts',
          columns: ['id', 'currency_code', 'is_archived'],
          where: 'id = ?',
          whereArgs: [destinationAccountId],
          limit: 1,
        );
        if (destinationRows.isEmpty ||
            destinationRows.first['is_archived'] == 1 ||
            destinationRows.first['currency_code'] != currency) {
          throw StateError(
              'Select an active destination account with matching currency.');
        }
      } else {
        if (destinationAccountId != null) {
          throw ArgumentError(
              'Income and expense cannot have a destination account.');
        }
        if (categoryId != null) {
          final categoryRows = await txn.query(
            'categories',
            columns: ['kind', 'is_archived'],
            where: 'id = ?',
            whereArgs: [categoryId],
            limit: 1,
          );
          if (categoryRows.isEmpty ||
              categoryRows.first['is_archived'] == 1 ||
              categoryRows.first['kind'] != kind) {
            throw StateError(
                'Select an active category matching the transaction type.');
          }
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {
          'amount_minor': amountMinor,
          'occurred_at': occurredAt,
          'note': note,
          'account_id': accountId,
          'destination_account_id': destinationAccountId,
          'category_id': categoryId,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('audit_events', {
        'id':
            'txn_${id}_financial_edit_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'financial_details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Updates editable transaction fields without changing its account/category links.
  /// Balance effects are recalculated from the updated row, never cached.
  Future<void> updateDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
  }) async {
    ensureOwner();
    if (amountMinor <= 0)
      throw ArgumentError('Transaction amount must be positive.');
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['is_deleted'] == 1) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'amount_minor': amountMinor,
            'occurred_at': occurredAt,
            'note': note,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_edited_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  Future<List<Map<String, Object?>>> listDeleted({
    int limit = 5000,
    String query = '',
  }) async {
    ensureOwner();
    final term = query.trim().toLowerCase();
    final pattern = '%$term%';
    return database.rawQuery('''
      SELECT t.*,
        (
          SELECT MAX(a.occurred_at)
          FROM audit_events a
          WHERE a.entity_type = 'transaction'
            AND a.entity_id = t.id
            AND a.action = 'soft_deleted'
        ) AS deleted_at
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE t.is_deleted = 1 AND (
        ? = '' OR
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ?
      )
      ORDER BY COALESCE(deleted_at, t.updated_at) DESC,
        t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', [
      term,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      limit.clamp(1, 5000),
    ]);
  }

  Future<void> restore(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] != 1) {
        throw StateError('Transaction is not in Bin.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'is_deleted': 0,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_restored_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'restored',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Assigns one active category to a compatible group of transactions.
  /// The whole update is rolled back if any row is invalid or ledger-controlled.
  Future<int> updateCategoryMany({
    required List<String> ids,
    required String categoryId,
  }) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError(
          'A bulk category update cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final categories = await txn.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('The selected category is unavailable.');
      }
      final categoryKind = categories.first['kind'] as String;
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'kind', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty || rows.first['is_deleted'] == 1) {
          throw StateError('A selected transaction is no longer active.');
        }
        if (rows.first['kind'] != categoryKind || categoryKind == 'transfer') {
          throw StateError(
              'The category does not match every selected transaction.');
        }
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'category_id': categoryId, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_category_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'category_updated',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  /// Creates a copy of an active, non-ledger transaction. Bank reference codes
  /// are intentionally not copied because they identify the original payment.
  Future<void> duplicate({
    required String originalId,
    required String newId,
  }) async {
    ensureOwner();
    if (newId.trim().isEmpty)
      throw ArgumentError('New transaction ID is required.');
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [originalId],
        limit: 1,
      );
      if (rows.isEmpty)
        throw StateError('The original transaction is unavailable.');
      await _ensureNotLedgerSettlementLinked(txn, originalId);
      final row = rows.first;
      final copy = MoneyTransactionRecord(
        id: newId,
        kind: row['kind'] as String,
        amountMinor: (row['amount_minor'] as num).toInt(),
        currencyCode: row['currency_code'] as String,
        occurredAt: row['occurred_at'] as String,
        accountId: row['account_id'] as String,
        categoryId: row['category_id'] as String?,
        destinationAccountId: row['destination_account_id'] as String?,
        note: row['note'] as String?,
        counterpartyName: row['counterparty_name'] as String?,
        referenceCode: null,
      );
      await _insertValidated(txn, copy, DateTime.now().toUtc());
      await txn.insert('audit_events', {
        'id': 'txn_${newId}_duplicated',
        'entity_type': 'transaction',
        'entity_id': newId,
        'action': 'duplicated',
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
        'details_json': jsonEncode({'source_transaction_id': originalId}),
      });
    });
  }

  /// Moves a selected group of active transactions to Bin atomically.
  /// If any item is ledger-settlement-linked, the whole batch is rejected.
  Future<int> softDeleteMany(List<String> ids) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError('A bulk delete cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty)
          throw StateError('A selected transaction no longer exists.');
        if (rows.first['is_deleted'] == 1) continue;
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'is_deleted': 1, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'soft_deleted',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  Future<void> softDelete(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] == 1) return;
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {'is_deleted': 1, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      final auditId =
          'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}';
      await txn.insert('audit_events', {
        'id': auditId,
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'soft_deleted',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }
}

/// Profile-scoped bank-SMS import attempt history. Successful rows are
/// committed atomically with their transactions; failed rows contain only
/// aggregate counts and a generic failure code, never SMS or financial data.
final class BankSmsImportHistoryRepository extends _ProfileRepository {
  BankSmsImportHistoryRepository(super.profileId, super.database);

  Future<void> recordFailure({
    required String batchId,
    required int detectedCount,
    required int selectedCount,
    required int duplicateCount,
    required int invalidCount,
  }) async {
    ensureOwner();
    if (batchId.trim().isEmpty ||
        [detectedCount, selectedCount, duplicateCount, invalidCount]
            .any((value) => value < 0)) {
      throw ArgumentError('Invalid SMS import failure summary.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      await txn.insert('audit_events', {
        'id': 'sms_import_failed_$batchId',
        'entity_type': 'bank_sms_import_batch',
        'entity_id': batchId,
        'action': 'failed',
        'occurred_at': now,
        // Metadata-only by design. Do not add SMS bodies or financial fields.
        'details_json': jsonEncode({
          'detected_count': detectedCount,
          'selected_count': selectedCount,
          'duplicate_count': duplicateCount,
          'invalid_count': invalidCount,
          'failure_code': 'atomic_batch_save_failed',
        }),
      });
    });
  }

  Future<List<Map<String, Object?>>> list({int limit = 20}) async {
    ensureOwner();
    if (limit < 1 || limit > 100) {
      throw ArgumentError('History limit must be between 1 and 100.');
    }
    return database.query(
      'audit_events',
      columns: ['id', 'entity_id', 'action', 'occurred_at', 'details_json'],
      where: "entity_type = ? AND action IN (?, ?)",
      whereArgs: ['bank_sms_import_batch', 'imported', 'failed'],
      orderBy: 'occurred_at DESC, id DESC',
      limit: limit,
    );
  }
}
).hasMatch(account.currencyCode)) {
      throw ArgumentError.value(
        account.currencyCode,
        'currencyCode',
        'Currency code must be exactly three uppercase ASCII letters.',
      );
    }
    final last4 = _normalizeLast4(account.accountLast4);
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('accounts', {
      'id': id,
      'name': name,
      'account_type': account.type,
      'account_last4': last4,
      'currency_code': account.currencyCode,
      'opening_balance_minor': account.openingBalanceMinor,
      'created_at': now,
      'updated_at': now,
    });
  }

  String? _normalizeLast4(String? value) {
    final clean = value?.trim();
    if (clean == null || clean.isEmpty) return null;
    if (!RegExp(r'^\d{4}$').hasMatch(clean)) {
      throw ArgumentError(
          'Bank account suffix must contain exactly four digits.');
    }
    return clean;
  }

  Future<void> updateAccountLast4(String id, String? last4) async {
    ensureOwner();
    await database.update(
      'accounts',
      {
        'account_last4': _normalizeLast4(last4),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'accounts',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'name COLLATE NOCASE ASC',
    );
  }

  Future<AccountBalance> balance(String accountId) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.id = ?
      GROUP BY a.id
    ''', [accountId]);
    if (rows.isEmpty) throw StateError('Account not found in this profile.');
    final row = rows.first;
    int value(String key) => (row[key] as num).toInt();
    return AccountBalance(
      accountId: row['account_id'] as String,
      currencyCode: row['currency_code'] as String,
      openingBalanceMinor: value('opening_balance_minor'),
      incomeMinor: value('income_minor'),
      expenseMinor: value('expense_minor'),
      transferInMinor: value('transfer_in_minor'),
      transferOutMinor: value('transfer_out_minor'),
    );
  }

  Future<List<AccountBalance>> allBalances() async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id
      ORDER BY a.name COLLATE NOCASE ASC
    ''');
    int value(Map<String, Object?> row, String key) =>
        (row[key] as num).toInt();
    return rows
        .map((row) => AccountBalance(
              accountId: row['account_id'] as String,
              currencyCode: row['currency_code'] as String,
              openingBalanceMinor: value(row, 'opening_balance_minor'),
              incomeMinor: value(row, 'income_minor'),
              expenseMinor: value(row, 'expense_minor'),
              transferInMinor: value(row, 'transfer_in_minor'),
              transferOutMinor: value(row, 'transfer_out_minor'),
            ))
        .toList();
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Account name is required.');
    await database.update(
      'accounts',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final accounts = await txn.query(
        'accounts',
        columns: ['id', 'is_archived'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (accounts.isEmpty || accounts.first['is_archived'] == 1) {
        throw StateError('Active account not found.');
      }
      final recurring = await txn.query(
        'recurring_rules',
        columns: ['id'],
        where:
            'is_active = 1 AND (account_id = ? OR destination_account_id = ?)',
        whereArgs: [id, id],
        limit: 1,
      );
      if (recurring.isNotEmpty) {
        throw StateError(
          'Pause or delete active recurring reminders using this account before archiving it.',
        );
      }
      await txn.update(
        'accounts',
        {
          'is_archived': 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ? AND is_archived = 0',
        whereArgs: [id],
      );
    });
  }
}

final class CategoryRepository extends _ProfileRepository {
  CategoryRepository(super.profileId, super.database);

  Future<void> create(CategoryRecord category) async {
    ensureOwner();
    final id = category.id.trim();
    final name = category.name.trim();
    if (id.isEmpty) throw ArgumentError('Category ID is required.');
    if (name.isEmpty) throw ArgumentError('Category name is required.');
    if (category.kind != 'income' && category.kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }

    if (category.parentId != null) {
      final parents = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived', 'parent_id'],
        where: 'id = ?',
        whereArgs: [category.parentId],
        limit: 1,
      );
      if (parents.isEmpty ||
          parents.first['is_archived'] == 1 ||
          parents.first['kind'] != category.kind ||
          parents.first['parent_id'] != null) {
        throw StateError(
            'Subcategory parent must be an active top-level category of the same type.');
      }
    }

    // Avoid duplicate active names within the same category tree. Compare
    // case-insensitively and trim input so UI and repository enforce one rule.
    final sameName = await database.query(
      'categories',
      columns: ['id', 'parent_id'],
      where: 'kind = ? AND is_archived = 0 AND name = ? COLLATE NOCASE',
      whereArgs: [category.kind, name],
    );
    if (sameName.any((row) => row['parent_id'] == category.parentId)) {
      throw StateError('An active category with this name already exists here.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('categories', {
      'id': id,
      'name': name,
      'kind': category.kind,
      'parent_id': category.parentId,
      'icon_code_point': category.iconCodePoint,
      'color_argb': category.colorArgb,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> listAll({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'categories',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'kind, parent_id, name COLLATE NOCASE',
    );
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name is required.');
    await database.update(
      'categories',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    final children = await database.query(
      'categories',
      columns: ['id'],
      where: 'parent_id = ? AND is_archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (children.isNotEmpty) {
      throw StateError('Archive or move the subcategories first.');
    }
    final used = await database.query(
      'money_transactions',
      columns: ['id'],
      where: 'category_id = ? AND is_deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (used.isNotEmpty) {
      throw StateError(
          'This category is used by transactions. Keep it for history instead of archiving it.');
    }
    final recurring = await database.query(
      'recurring_rules',
      columns: ['id'],
      where: 'category_id = ? AND is_active = 1',
      whereArgs: [id],
      limit: 1,
    );
    if (recurring.isNotEmpty) {
      throw StateError(
        'Pause or delete active recurring reminders using this category before archiving it.',
      );
    }
    await database.update(
      'categories',
      {
        'is_archived': 1,
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list(String kind) {
    ensureOwner();
    if (kind != 'income' && kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }
    return database.query(
      'categories',
      where: 'kind = ? AND is_archived = 0',
      whereArgs: [kind],
      orderBy: 'parent_id, name COLLATE NOCASE',
    );
  }
}

final class BudgetRepository extends _ProfileRepository {
  BudgetRepository(super.profileId, super.database);

  Future<void> create({
    required String id,
    required String name,
    required String periodType,
    required String periodStart,
    required String periodEnd,
    required int amountMinor,
    String currencyCode = 'INR',
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(currencyCode, 'currencyCode',
          'Expected a three-letter uppercase currency code.');
    }
    if (!{'weekly', 'monthly', 'yearly'}.contains(periodType)) {
      throw ArgumentError('Unsupported budget period.');
    }
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (periodEnd.compareTo(periodStart) <= 0) {
      throw ArgumentError('Budget end must be after its start.');
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('budgets', {
      'id': id,
      'name': name.trim(),
      'period_type': periodType,
      'period_start': periodStart,
      'period_end': periodEnd,
      'amount_minor': amountMinor,
      'currency_code': currencyCode,
      'category_id': categoryId,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'budgets',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'period_start DESC, name COLLATE NOCASE ASC',
    );
  }

  Future<int> spentMinor(Map<String, Object?> budget) async {
    ensureOwner();
    final categoryId = budget['category_id'] as String?;
    final rows = await database.rawQuery("""
      SELECT COALESCE(SUM(amount_minor), 0) AS spent_minor
      FROM money_transactions
      WHERE is_deleted = 0
        AND kind = 'expense'
        AND currency_code = ?
        AND occurred_at >= ?
        AND occurred_at < ?
        AND (? IS NULL OR category_id = ?)
    """, [
      (budget['currency_code'] as String?) ?? 'INR',
      budget['period_start'],
      budget['period_end'],
      categoryId,
      categoryId,
    ]);
    return (rows.first['spent_minor'] as num).toInt();
  }

  Future<void> updateDetails({
    required String id,
    required String name,
    required int amountMinor,
    String? currencyCode,
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (currencyCode != null && !RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Expected a three-letter uppercase currency code.',
      );
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final values = <String, Object?>{
      'name': name.trim(),
      'amount_minor': amountMinor,
      'category_id': categoryId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (currencyCode != null) values['currency_code'] = currencyCode;
    final changed = await database.update(
      'budgets',
      values,
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw StateError('Budget was not found or is archived.');
    }
  }

  Future<void> setArchived(String id, bool archived) async {
    ensureOwner();
    await database.update(
      'budgets',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) => setArchived(id, true);
}

final class TransactionRepository extends _ProfileRepository {
  TransactionRepository(super.profileId, super.database);

  /// Ledger settlement finance rows are controlled by LedgerRepository.
  /// Generic transaction edits/deletes would otherwise desynchronize the
  /// settlement amount, account movement, or reversal lifecycle.
  Future<void> _ensureNotLedgerSettlementLinked(
    ProfileDatabaseHandle executor,
    String transactionId,
  ) async {
    final links = await executor.rawQuery('''
      SELECT s.id
      FROM ledger_settlements s
      LEFT JOIN money_transactions reversal
        ON reversal.reference_code = 'ledger-reversal:' || s.id
      WHERE s.transaction_id = ? OR reversal.id = ?
      LIMIT 1
    ''', [transactionId, transactionId]);
    if (links.isNotEmpty) {
      throw StateError(
        'This transaction belongs to a ledger settlement. Edit or reverse it from Ledger.',
      );
    }
  }

  Future<void> create(MoneyTransactionRecord transaction) async {
    await createMany([transaction]);
  }

  /// Inserts a group of transactions atomically. If any row fails validation,
  /// uniqueness, foreign-key, or audit-event insertion, the database rolls
  /// back the entire batch. Importers should use this instead of repeated
  /// [create] calls when partial imports would be misleading.
  void _validateTransactionShape(MoneyTransactionRecord transaction) {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }
  }

  Future<void> createMany(
    List<MoneyTransactionRecord> transactions, {
    Map<String, Object?>? importSummary,
  }) async {
    ensureOwner();
    if (transactions.isEmpty) return;
    if (transactions.length > 5000) {
      throw ArgumentError('A transaction batch cannot exceed 5,000 rows.');
    }

    // Reject malformed transaction shapes before opening a database
    // transaction. Account/category existence and uniqueness remain checked
    // inside the transaction to avoid races between validation and insert.
    for (final transaction in transactions) {
      _validateTransactionShape(transaction);
    }

    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final createdAt = DateTime.now().toUtc();
      for (final transaction in transactions) {
        await _insertValidated(txn, transaction, createdAt);
      }
      if (importSummary != null) {
        final batchId = (importSummary['batch_id'] as String?)?.trim();
        if (batchId == null || batchId.isEmpty) {
          throw ArgumentError('Import batch ID is required.');
        }
        await txn.insert('audit_events', {
          'id': 'sms_import_$batchId',
          'entity_type': 'bank_sms_import_batch',
          'entity_id': batchId,
          'action': 'imported',
          'occurred_at': createdAt.toIso8601String(),
          'details_json': jsonEncode(importSummary),
        });
      }
    });
  }

  Future<void> _insertValidated(
    ProfileDatabaseHandle executor,
    MoneyTransactionRecord transaction,
    DateTime createdAt,
  ) async {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    final referenceCode = transaction.referenceCode?.trim();
    if (referenceCode != null && referenceCode.isNotEmpty) {
      final duplicateReference = await executor.rawQuery('''
        SELECT id FROM money_transactions
        WHERE is_deleted = 0 AND UPPER(TRIM(reference_code)) = UPPER(?)
        LIMIT 1
      ''', [referenceCode]);
      if (duplicateReference.isNotEmpty) {
        throw StateError(
            'A transaction with this bank reference already exists.');
      }
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }

    final existingRows = await executor.query(
      'money_transactions',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [transaction.id],
      limit: 1,
    );
    if (existingRows.isNotEmpty) {
      throw StateError('Transaction ID already exists.');
    }

    final sourceRows = await executor.query(
      'accounts',
      columns: ['id', 'currency_code', 'is_archived'],
      where: 'id = ?',
      whereArgs: [transaction.accountId],
      limit: 1,
    );
    if (sourceRows.isEmpty || sourceRows.first['is_archived'] == 1) {
      throw StateError('Source account does not exist or is archived.');
    }
    if (sourceRows.first['currency_code'] != transaction.currencyCode) {
      throw StateError(
          'Transaction currency must match the source account currency.');
    }

    if (transaction.kind == 'transfer') {
      final destinationRows = await executor.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.destinationAccountId],
        limit: 1,
      );
      if (destinationRows.isEmpty ||
          destinationRows.first['is_archived'] == 1) {
        throw StateError('Destination account does not exist or is archived.');
      }
      if (destinationRows.first['currency_code'] != transaction.currencyCode) {
        throw StateError('Transfer accounts must use the same currency.');
      }
    }

    if (transaction.categoryId != null) {
      final categories = await executor.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('Category does not exist or is archived.');
      }
      if (categories.first['kind'] != transaction.kind) {
        throw StateError('Category type does not match transaction type.');
      }
    }

    final createdAtIso = createdAt.toIso8601String();
    await executor.insert('money_transactions', transaction.toMap(createdAt));
    await executor.insert('audit_events', {
      'id': 'txn_${transaction.id}',
      'entity_type': 'transaction',
      'entity_id': transaction.id,
      'action': 'created',
      'occurred_at': createdAtIso,
      'details_json': null,
    });
  }

  Future<List<Map<String, Object?>>> list({
    String? kind,
    String? accountId,
    String? categoryId,
    String? fromUtc,
    String? toUtc,
    int limit = 500,
  }) async {
    ensureOwner();
    final clauses = <String>['is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null) {
      clauses.add('kind = ?');
      args.add(kind);
    }
    if (accountId != null) {
      clauses.add('(account_id = ? OR destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null) {
      clauses.add('category_id = ?');
      args.add(categoryId);
    }
    if (fromUtc != null) {
      clauses.add('occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('occurred_at < ?');
      args.add(toUtc);
    }
    return database.query(
      'money_transactions',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'occurred_at DESC, created_at DESC, id DESC',
      limit: limit.clamp(1, 5000),
    );
  }

  /// Loads one stable page of transaction history using a descending keyset cursor.
  /// The cursor is the final row from the previous page, avoiding OFFSET scans and
  /// preventing duplicates when older pages are appended.
  /// Searches and filters the complete transaction table before paging.
  /// Search spans transaction text, both account names, category, kind,
  /// currency, reference and counterparty fields.
  Future<List<Map<String, Object?>>> searchPage({
    String? kind,
    String? accountId,
    String? categoryId,
    String? currencyCode,
    String? fromUtc,
    String? toUtc,
    int? minAmountMinor,
    int? maxAmountMinor,
    String query = '',
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    final clauses = <String>['t.is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null && kind != 'all') {
      clauses.add('t.kind = ?');
      args.add(kind);
    }
    if (accountId != null && accountId != 'all') {
      clauses.add('(t.account_id = ? OR t.destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null && categoryId != 'all') {
      clauses.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (currencyCode != null && currencyCode != 'all') {
      if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
        throw ArgumentError.value(currencyCode, 'currencyCode',
            'Expected a three-letter uppercase currency code.');
      }
      clauses.add('t.currency_code = ?');
      args.add(currencyCode);
    }
    if ((minAmountMinor != null || maxAmountMinor != null) &&
        (currencyCode == null || currencyCode == 'all')) {
      throw ArgumentError('Amount bounds require one selected currency.');
    }
    if (fromUtc != null) {
      clauses.add('t.occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('t.occurred_at < ?');
      args.add(toUtc);
    }
    if (minAmountMinor != null) {
      clauses.add('t.amount_minor >= ?');
      args.add(minAmountMinor);
    }
    if (maxAmountMinor != null) {
      clauses.add('t.amount_minor <= ?');
      args.add(maxAmountMinor);
    }
    final term = query.trim();
    if (term.isNotEmpty) {
      final pattern = '%${term.toLowerCase()}%';
      clauses.add('''(
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ?
      )''');
      args.addAll(List<Object?>.filled(9, pattern));
    }
    if (hasCursor) {
      clauses.add('''(
        t.occurred_at < ? OR
        (t.occurred_at = ? AND t.created_at < ?) OR
        (t.occurred_at = ? AND t.created_at = ? AND t.id < ?)
      )''');
      args.addAll([
        beforeOccurredAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeId,
      ]);
    }
    args.add(limit);
    return database.rawQuery('''
      SELECT t.*
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE ${clauses.join(' AND ')}
      ORDER BY t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', args);
  }

  Future<List<Map<String, Object?>>> listPage({
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    if (!hasCursor) {
      return database.query(
        'money_transactions',
        where: 'is_deleted = 0',
        orderBy: 'occurred_at DESC, created_at DESC, id DESC',
        limit: limit,
      );
    }
    return database.rawQuery('''
      SELECT * FROM money_transactions
      WHERE is_deleted = 0 AND (
        occurred_at < ? OR
        (occurred_at = ? AND created_at < ?) OR
        (occurred_at = ? AND created_at = ? AND id < ?)
      )
      ORDER BY occurred_at DESC, created_at DESC, id DESC
      LIMIT ?
    ''', [
      beforeOccurredAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeId,
      limit,
    ]);
  }

  /// A transfer is one logical row with source and destination accounts,
  /// so reports must exclude it from income and expense totals.
  Future<Map<String, Map<String, int>>> cashFlowTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT currency_code,
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COUNT(CASE WHEN kind = 'income' THEN 1 END) AS income_count,
        COUNT(CASE WHEN kind = 'expense' THEN 1 END) AS expense_count
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
      GROUP BY currency_code
      ORDER BY currency_code
    ''', [fromUtc, toUtc]);
    return {
      for (final row in rows)
        row['currency_code'] as String: {
          'income_minor': (row['income_minor'] as num).toInt(),
          'expense_minor': (row['expense_minor'] as num).toInt(),
          'income_count': (row['income_count'] as num).toInt(),
          'expense_count': (row['expense_count'] as num).toInt(),
        },
    };
  }

  /// Account-level activity for a date range. Every amount remains in the
  /// account/transaction currency; callers must not combine currency groups.
  Future<List<Map<String, Object?>>> accountActivityTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.name AS account_name,
        a.currency_code AS currency_code,
        COALESCE(SUM(CASE
          WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor,
        COUNT(t.id) AS transaction_count
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id, a.name, a.currency_code
      ORDER BY a.currency_code, a.name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT t.currency_code,
        t.category_id,
        COALESCE(c.name, 'Uncategorised') AS category_name,
        SUM(t.amount_minor) AS expense_minor,
        COUNT(*) AS transaction_count
      FROM money_transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.is_deleted = 0
        AND t.kind = 'expense'
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
      GROUP BY t.currency_code, t.category_id, c.name
      ORDER BY t.currency_code, expense_minor DESC,
        category_name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<Map<String, int>> cashFlowTotals({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN kind = 'transfer' THEN amount_minor ELSE 0 END), 0) AS transfer_minor
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
    ''', [fromUtc, toUtc]);
    return {
      'income_minor': (rows.first['income_minor'] as num).toInt(),
      'expense_minor': (rows.first['expense_minor'] as num).toInt(),
      'transfer_minor': (rows.first['transfer_minor'] as num).toInt(),
    };
  }

  /// Updates all user-editable financial links while preserving transaction kind.
  /// Every account/category reference is revalidated inside the same transaction.
  Future<void> updateFinancialDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
    required String accountId,
    required String? destinationAccountId,
    required String? categoryId,
  }) async {
    ensureOwner();
    if (amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }

    await database.transaction((txn) async {
      final existingRows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final existing = existingRows.first;
      final kind = existing['kind'] as String;
      final currency = existing['currency_code'] as String;

      final sourceRows = await txn.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [accountId],
        limit: 1,
      );
      if (sourceRows.isEmpty ||
          sourceRows.first['is_archived'] == 1 ||
          sourceRows.first['currency_code'] != currency) {
        throw StateError(
            'Select an active source account with matching currency.');
      }

      if (kind == 'transfer') {
        if (destinationAccountId == null ||
            destinationAccountId == accountId ||
            categoryId != null) {
          throw ArgumentError(
              'Transfer requires two different accounts and no category.');
        }
        final destinationRows = await txn.query(
          'accounts',
          columns: ['id', 'currency_code', 'is_archived'],
          where: 'id = ?',
          whereArgs: [destinationAccountId],
          limit: 1,
        );
        if (destinationRows.isEmpty ||
            destinationRows.first['is_archived'] == 1 ||
            destinationRows.first['currency_code'] != currency) {
          throw StateError(
              'Select an active destination account with matching currency.');
        }
      } else {
        if (destinationAccountId != null) {
          throw ArgumentError(
              'Income and expense cannot have a destination account.');
        }
        if (categoryId != null) {
          final categoryRows = await txn.query(
            'categories',
            columns: ['kind', 'is_archived'],
            where: 'id = ?',
            whereArgs: [categoryId],
            limit: 1,
          );
          if (categoryRows.isEmpty ||
              categoryRows.first['is_archived'] == 1 ||
              categoryRows.first['kind'] != kind) {
            throw StateError(
                'Select an active category matching the transaction type.');
          }
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {
          'amount_minor': amountMinor,
          'occurred_at': occurredAt,
          'note': note,
          'account_id': accountId,
          'destination_account_id': destinationAccountId,
          'category_id': categoryId,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('audit_events', {
        'id':
            'txn_${id}_financial_edit_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'financial_details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Updates editable transaction fields without changing its account/category links.
  /// Balance effects are recalculated from the updated row, never cached.
  Future<void> updateDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
  }) async {
    ensureOwner();
    if (amountMinor <= 0)
      throw ArgumentError('Transaction amount must be positive.');
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['is_deleted'] == 1) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'amount_minor': amountMinor,
            'occurred_at': occurredAt,
            'note': note,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_edited_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  Future<List<Map<String, Object?>>> listDeleted({
    int limit = 5000,
    String query = '',
  }) async {
    ensureOwner();
    final term = query.trim().toLowerCase();
    final pattern = '%$term%';
    return database.rawQuery('''
      SELECT t.*,
        (
          SELECT MAX(a.occurred_at)
          FROM audit_events a
          WHERE a.entity_type = 'transaction'
            AND a.entity_id = t.id
            AND a.action = 'soft_deleted'
        ) AS deleted_at
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE t.is_deleted = 1 AND (
        ? = '' OR
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ?
      )
      ORDER BY COALESCE(deleted_at, t.updated_at) DESC,
        t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', [
      term,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      limit.clamp(1, 5000),
    ]);
  }

  Future<void> restore(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] != 1) {
        throw StateError('Transaction is not in Bin.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'is_deleted': 0,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_restored_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'restored',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Assigns one active category to a compatible group of transactions.
  /// The whole update is rolled back if any row is invalid or ledger-controlled.
  Future<int> updateCategoryMany({
    required List<String> ids,
    required String categoryId,
  }) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError(
          'A bulk category update cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final categories = await txn.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('The selected category is unavailable.');
      }
      final categoryKind = categories.first['kind'] as String;
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'kind', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty || rows.first['is_deleted'] == 1) {
          throw StateError('A selected transaction is no longer active.');
        }
        if (rows.first['kind'] != categoryKind || categoryKind == 'transfer') {
          throw StateError(
              'The category does not match every selected transaction.');
        }
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'category_id': categoryId, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_category_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'category_updated',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  /// Creates a copy of an active, non-ledger transaction. Bank reference codes
  /// are intentionally not copied because they identify the original payment.
  Future<void> duplicate({
    required String originalId,
    required String newId,
  }) async {
    ensureOwner();
    if (newId.trim().isEmpty)
      throw ArgumentError('New transaction ID is required.');
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [originalId],
        limit: 1,
      );
      if (rows.isEmpty)
        throw StateError('The original transaction is unavailable.');
      await _ensureNotLedgerSettlementLinked(txn, originalId);
      final row = rows.first;
      final copy = MoneyTransactionRecord(
        id: newId,
        kind: row['kind'] as String,
        amountMinor: (row['amount_minor'] as num).toInt(),
        currencyCode: row['currency_code'] as String,
        occurredAt: row['occurred_at'] as String,
        accountId: row['account_id'] as String,
        categoryId: row['category_id'] as String?,
        destinationAccountId: row['destination_account_id'] as String?,
        note: row['note'] as String?,
        counterpartyName: row['counterparty_name'] as String?,
        referenceCode: null,
      );
      await _insertValidated(txn, copy, DateTime.now().toUtc());
      await txn.insert('audit_events', {
        'id': 'txn_${newId}_duplicated',
        'entity_type': 'transaction',
        'entity_id': newId,
        'action': 'duplicated',
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
        'details_json': jsonEncode({'source_transaction_id': originalId}),
      });
    });
  }

  /// Moves a selected group of active transactions to Bin atomically.
  /// If any item is ledger-settlement-linked, the whole batch is rejected.
  Future<int> softDeleteMany(List<String> ids) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError('A bulk delete cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty)
          throw StateError('A selected transaction no longer exists.');
        if (rows.first['is_deleted'] == 1) continue;
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'is_deleted': 1, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'soft_deleted',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  Future<void> softDelete(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] == 1) return;
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {'is_deleted': 1, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      final auditId =
          'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}';
      await txn.insert('audit_events', {
        'id': auditId,
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'soft_deleted',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }
}

/// Profile-scoped bank-SMS import attempt history. Successful rows are
/// committed atomically with their transactions; failed rows contain only
/// aggregate counts and a generic failure code, never SMS or financial data.
final class BankSmsImportHistoryRepository extends _ProfileRepository {
  BankSmsImportHistoryRepository(super.profileId, super.database);

  Future<void> recordFailure({
    required String batchId,
    required int detectedCount,
    required int selectedCount,
    required int duplicateCount,
    required int invalidCount,
  }) async {
    ensureOwner();
    if (batchId.trim().isEmpty ||
        [detectedCount, selectedCount, duplicateCount, invalidCount]
            .any((value) => value < 0)) {
      throw ArgumentError('Invalid SMS import failure summary.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      await txn.insert('audit_events', {
        'id': 'sms_import_failed_$batchId',
        'entity_type': 'bank_sms_import_batch',
        'entity_id': batchId,
        'action': 'failed',
        'occurred_at': now,
        // Metadata-only by design. Do not add SMS bodies or financial fields.
        'details_json': jsonEncode({
          'detected_count': detectedCount,
          'selected_count': selectedCount,
          'duplicate_count': duplicateCount,
          'invalid_count': invalidCount,
          'failure_code': 'atomic_batch_save_failed',
        }),
      });
    });
  }

  Future<List<Map<String, Object?>>> list({int limit = 20}) async {
    ensureOwner();
    if (limit < 1 || limit > 100) {
      throw ArgumentError('History limit must be between 1 and 100.');
    }
    return database.query(
      'audit_events',
      columns: ['id', 'entity_id', 'action', 'occurred_at', 'details_json'],
      where: "entity_type = ? AND action IN (?, ?)",
      whereArgs: ['bank_sms_import_batch', 'imported', 'failed'],
      orderBy: 'occurred_at DESC, id DESC',
      limit: limit,
    );
  }
}
).hasMatch(clean)) {
      throw ArgumentError(
          'Bank account suffix must contain exactly four digits.');
    }
    return clean;
  }

  Future<void> updateAccountLast4(String id, String? last4) async {
    ensureOwner();
    await database.update(
      'accounts',
      {
        'account_last4': _normalizeLast4(last4),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'accounts',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'name COLLATE NOCASE ASC',
    );
  }

  Future<AccountBalance> balance(String accountId) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.id = ?
      GROUP BY a.id
    ''', [accountId]);
    if (rows.isEmpty) throw StateError('Account not found in this profile.');
    final row = rows.first;
    int value(String key) => (row[key] as num).toInt();
    return AccountBalance(
      accountId: row['account_id'] as String,
      currencyCode: row['currency_code'] as String,
      openingBalanceMinor: value('opening_balance_minor'),
      incomeMinor: value('income_minor'),
      expenseMinor: value('expense_minor'),
      transferInMinor: value('transfer_in_minor'),
      transferOutMinor: value('transfer_out_minor'),
    );
  }

  Future<List<AccountBalance>> allBalances() async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id
      ORDER BY a.name COLLATE NOCASE ASC
    ''');
    int value(Map<String, Object?> row, String key) =>
        (row[key] as num).toInt();
    return rows
        .map((row) => AccountBalance(
              accountId: row['account_id'] as String,
              currencyCode: row['currency_code'] as String,
              openingBalanceMinor: value(row, 'opening_balance_minor'),
              incomeMinor: value(row, 'income_minor'),
              expenseMinor: value(row, 'expense_minor'),
              transferInMinor: value(row, 'transfer_in_minor'),
              transferOutMinor: value(row, 'transfer_out_minor'),
            ))
        .toList();
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Account name is required.');
    await database.update(
      'accounts',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final accounts = await txn.query(
        'accounts',
        columns: ['id', 'is_archived'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (accounts.isEmpty || accounts.first['is_archived'] == 1) {
        throw StateError('Active account not found.');
      }
      final recurring = await txn.query(
        'recurring_rules',
        columns: ['id'],
        where:
            'is_active = 1 AND (account_id = ? OR destination_account_id = ?)',
        whereArgs: [id, id],
        limit: 1,
      );
      if (recurring.isNotEmpty) {
        throw StateError(
          'Pause or delete active recurring reminders using this account before archiving it.',
        );
      }
      await txn.update(
        'accounts',
        {
          'is_archived': 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ? AND is_archived = 0',
        whereArgs: [id],
      );
    });
  }
}

final class CategoryRepository extends _ProfileRepository {
  CategoryRepository(super.profileId, super.database);

  Future<void> create(CategoryRecord category) async {
    ensureOwner();
    final id = category.id.trim();
    final name = category.name.trim();
    if (id.isEmpty) throw ArgumentError('Category ID is required.');
    if (name.isEmpty) throw ArgumentError('Category name is required.');
    if (category.kind != 'income' && category.kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }

    if (category.parentId != null) {
      final parents = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived', 'parent_id'],
        where: 'id = ?',
        whereArgs: [category.parentId],
        limit: 1,
      );
      if (parents.isEmpty ||
          parents.first['is_archived'] == 1 ||
          parents.first['kind'] != category.kind ||
          parents.first['parent_id'] != null) {
        throw StateError(
            'Subcategory parent must be an active top-level category of the same type.');
      }
    }

    // Avoid duplicate active names within the same category tree. Compare
    // case-insensitively and trim input so UI and repository enforce one rule.
    final sameName = await database.query(
      'categories',
      columns: ['id', 'parent_id'],
      where: 'kind = ? AND is_archived = 0 AND name = ? COLLATE NOCASE',
      whereArgs: [category.kind, name],
    );
    if (sameName.any((row) => row['parent_id'] == category.parentId)) {
      throw StateError('An active category with this name already exists here.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('categories', {
      'id': id,
      'name': name,
      'kind': category.kind,
      'parent_id': category.parentId,
      'icon_code_point': category.iconCodePoint,
      'color_argb': category.colorArgb,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> listAll({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'categories',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'kind, parent_id, name COLLATE NOCASE',
    );
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name is required.');
    await database.update(
      'categories',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    final children = await database.query(
      'categories',
      columns: ['id'],
      where: 'parent_id = ? AND is_archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (children.isNotEmpty) {
      throw StateError('Archive or move the subcategories first.');
    }
    final used = await database.query(
      'money_transactions',
      columns: ['id'],
      where: 'category_id = ? AND is_deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (used.isNotEmpty) {
      throw StateError(
          'This category is used by transactions. Keep it for history instead of archiving it.');
    }
    final recurring = await database.query(
      'recurring_rules',
      columns: ['id'],
      where: 'category_id = ? AND is_active = 1',
      whereArgs: [id],
      limit: 1,
    );
    if (recurring.isNotEmpty) {
      throw StateError(
        'Pause or delete active recurring reminders using this category before archiving it.',
      );
    }
    await database.update(
      'categories',
      {
        'is_archived': 1,
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list(String kind) {
    ensureOwner();
    if (kind != 'income' && kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }
    return database.query(
      'categories',
      where: 'kind = ? AND is_archived = 0',
      whereArgs: [kind],
      orderBy: 'parent_id, name COLLATE NOCASE',
    );
  }
}

final class BudgetRepository extends _ProfileRepository {
  BudgetRepository(super.profileId, super.database);

  Future<void> create({
    required String id,
    required String name,
    required String periodType,
    required String periodStart,
    required String periodEnd,
    required int amountMinor,
    String currencyCode = 'INR',
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(currencyCode, 'currencyCode',
          'Expected a three-letter uppercase currency code.');
    }
    if (!{'weekly', 'monthly', 'yearly'}.contains(periodType)) {
      throw ArgumentError('Unsupported budget period.');
    }
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (periodEnd.compareTo(periodStart) <= 0) {
      throw ArgumentError('Budget end must be after its start.');
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('budgets', {
      'id': id,
      'name': name.trim(),
      'period_type': periodType,
      'period_start': periodStart,
      'period_end': periodEnd,
      'amount_minor': amountMinor,
      'currency_code': currencyCode,
      'category_id': categoryId,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'budgets',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'period_start DESC, name COLLATE NOCASE ASC',
    );
  }

  Future<int> spentMinor(Map<String, Object?> budget) async {
    ensureOwner();
    final categoryId = budget['category_id'] as String?;
    final rows = await database.rawQuery("""
      SELECT COALESCE(SUM(amount_minor), 0) AS spent_minor
      FROM money_transactions
      WHERE is_deleted = 0
        AND kind = 'expense'
        AND currency_code = ?
        AND occurred_at >= ?
        AND occurred_at < ?
        AND (? IS NULL OR category_id = ?)
    """, [
      (budget['currency_code'] as String?) ?? 'INR',
      budget['period_start'],
      budget['period_end'],
      categoryId,
      categoryId,
    ]);
    return (rows.first['spent_minor'] as num).toInt();
  }

  Future<void> updateDetails({
    required String id,
    required String name,
    required int amountMinor,
    String? currencyCode,
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (currencyCode != null && !RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Expected a three-letter uppercase currency code.',
      );
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final values = <String, Object?>{
      'name': name.trim(),
      'amount_minor': amountMinor,
      'category_id': categoryId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (currencyCode != null) values['currency_code'] = currencyCode;
    final changed = await database.update(
      'budgets',
      values,
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw StateError('Budget was not found or is archived.');
    }
  }

  Future<void> setArchived(String id, bool archived) async {
    ensureOwner();
    await database.update(
      'budgets',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) => setArchived(id, true);
}

final class TransactionRepository extends _ProfileRepository {
  TransactionRepository(super.profileId, super.database);

  /// Ledger settlement finance rows are controlled by LedgerRepository.
  /// Generic transaction edits/deletes would otherwise desynchronize the
  /// settlement amount, account movement, or reversal lifecycle.
  Future<void> _ensureNotLedgerSettlementLinked(
    ProfileDatabaseHandle executor,
    String transactionId,
  ) async {
    final links = await executor.rawQuery('''
      SELECT s.id
      FROM ledger_settlements s
      LEFT JOIN money_transactions reversal
        ON reversal.reference_code = 'ledger-reversal:' || s.id
      WHERE s.transaction_id = ? OR reversal.id = ?
      LIMIT 1
    ''', [transactionId, transactionId]);
    if (links.isNotEmpty) {
      throw StateError(
        'This transaction belongs to a ledger settlement. Edit or reverse it from Ledger.',
      );
    }
  }

  Future<void> create(MoneyTransactionRecord transaction) async {
    await createMany([transaction]);
  }

  /// Inserts a group of transactions atomically. If any row fails validation,
  /// uniqueness, foreign-key, or audit-event insertion, the database rolls
  /// back the entire batch. Importers should use this instead of repeated
  /// [create] calls when partial imports would be misleading.
  void _validateTransactionShape(MoneyTransactionRecord transaction) {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }
  }

  Future<void> createMany(
    List<MoneyTransactionRecord> transactions, {
    Map<String, Object?>? importSummary,
  }) async {
    ensureOwner();
    if (transactions.isEmpty) return;
    if (transactions.length > 5000) {
      throw ArgumentError('A transaction batch cannot exceed 5,000 rows.');
    }

    // Reject malformed transaction shapes before opening a database
    // transaction. Account/category existence and uniqueness remain checked
    // inside the transaction to avoid races between validation and insert.
    for (final transaction in transactions) {
      _validateTransactionShape(transaction);
    }

    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final createdAt = DateTime.now().toUtc();
      for (final transaction in transactions) {
        await _insertValidated(txn, transaction, createdAt);
      }
      if (importSummary != null) {
        final batchId = (importSummary['batch_id'] as String?)?.trim();
        if (batchId == null || batchId.isEmpty) {
          throw ArgumentError('Import batch ID is required.');
        }
        await txn.insert('audit_events', {
          'id': 'sms_import_$batchId',
          'entity_type': 'bank_sms_import_batch',
          'entity_id': batchId,
          'action': 'imported',
          'occurred_at': createdAt.toIso8601String(),
          'details_json': jsonEncode(importSummary),
        });
      }
    });
  }

  Future<void> _insertValidated(
    ProfileDatabaseHandle executor,
    MoneyTransactionRecord transaction,
    DateTime createdAt,
  ) async {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    final referenceCode = transaction.referenceCode?.trim();
    if (referenceCode != null && referenceCode.isNotEmpty) {
      final duplicateReference = await executor.rawQuery('''
        SELECT id FROM money_transactions
        WHERE is_deleted = 0 AND UPPER(TRIM(reference_code)) = UPPER(?)
        LIMIT 1
      ''', [referenceCode]);
      if (duplicateReference.isNotEmpty) {
        throw StateError(
            'A transaction with this bank reference already exists.');
      }
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }

    final existingRows = await executor.query(
      'money_transactions',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [transaction.id],
      limit: 1,
    );
    if (existingRows.isNotEmpty) {
      throw StateError('Transaction ID already exists.');
    }

    final sourceRows = await executor.query(
      'accounts',
      columns: ['id', 'currency_code', 'is_archived'],
      where: 'id = ?',
      whereArgs: [transaction.accountId],
      limit: 1,
    );
    if (sourceRows.isEmpty || sourceRows.first['is_archived'] == 1) {
      throw StateError('Source account does not exist or is archived.');
    }
    if (sourceRows.first['currency_code'] != transaction.currencyCode) {
      throw StateError(
          'Transaction currency must match the source account currency.');
    }

    if (transaction.kind == 'transfer') {
      final destinationRows = await executor.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.destinationAccountId],
        limit: 1,
      );
      if (destinationRows.isEmpty ||
          destinationRows.first['is_archived'] == 1) {
        throw StateError('Destination account does not exist or is archived.');
      }
      if (destinationRows.first['currency_code'] != transaction.currencyCode) {
        throw StateError('Transfer accounts must use the same currency.');
      }
    }

    if (transaction.categoryId != null) {
      final categories = await executor.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('Category does not exist or is archived.');
      }
      if (categories.first['kind'] != transaction.kind) {
        throw StateError('Category type does not match transaction type.');
      }
    }

    final createdAtIso = createdAt.toIso8601String();
    await executor.insert('money_transactions', transaction.toMap(createdAt));
    await executor.insert('audit_events', {
      'id': 'txn_${transaction.id}',
      'entity_type': 'transaction',
      'entity_id': transaction.id,
      'action': 'created',
      'occurred_at': createdAtIso,
      'details_json': null,
    });
  }

  Future<List<Map<String, Object?>>> list({
    String? kind,
    String? accountId,
    String? categoryId,
    String? fromUtc,
    String? toUtc,
    int limit = 500,
  }) async {
    ensureOwner();
    final clauses = <String>['is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null) {
      clauses.add('kind = ?');
      args.add(kind);
    }
    if (accountId != null) {
      clauses.add('(account_id = ? OR destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null) {
      clauses.add('category_id = ?');
      args.add(categoryId);
    }
    if (fromUtc != null) {
      clauses.add('occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('occurred_at < ?');
      args.add(toUtc);
    }
    return database.query(
      'money_transactions',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'occurred_at DESC, created_at DESC, id DESC',
      limit: limit.clamp(1, 5000),
    );
  }

  /// Loads one stable page of transaction history using a descending keyset cursor.
  /// The cursor is the final row from the previous page, avoiding OFFSET scans and
  /// preventing duplicates when older pages are appended.
  /// Searches and filters the complete transaction table before paging.
  /// Search spans transaction text, both account names, category, kind,
  /// currency, reference and counterparty fields.
  Future<List<Map<String, Object?>>> searchPage({
    String? kind,
    String? accountId,
    String? categoryId,
    String? currencyCode,
    String? fromUtc,
    String? toUtc,
    int? minAmountMinor,
    int? maxAmountMinor,
    String query = '',
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    final clauses = <String>['t.is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null && kind != 'all') {
      clauses.add('t.kind = ?');
      args.add(kind);
    }
    if (accountId != null && accountId != 'all') {
      clauses.add('(t.account_id = ? OR t.destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null && categoryId != 'all') {
      clauses.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (currencyCode != null && currencyCode != 'all') {
      if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
        throw ArgumentError.value(currencyCode, 'currencyCode',
            'Expected a three-letter uppercase currency code.');
      }
      clauses.add('t.currency_code = ?');
      args.add(currencyCode);
    }
    if ((minAmountMinor != null || maxAmountMinor != null) &&
        (currencyCode == null || currencyCode == 'all')) {
      throw ArgumentError('Amount bounds require one selected currency.');
    }
    if (fromUtc != null) {
      clauses.add('t.occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('t.occurred_at < ?');
      args.add(toUtc);
    }
    if (minAmountMinor != null) {
      clauses.add('t.amount_minor >= ?');
      args.add(minAmountMinor);
    }
    if (maxAmountMinor != null) {
      clauses.add('t.amount_minor <= ?');
      args.add(maxAmountMinor);
    }
    final term = query.trim();
    if (term.isNotEmpty) {
      final pattern = '%${term.toLowerCase()}%';
      clauses.add('''(
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ?
      )''');
      args.addAll(List<Object?>.filled(9, pattern));
    }
    if (hasCursor) {
      clauses.add('''(
        t.occurred_at < ? OR
        (t.occurred_at = ? AND t.created_at < ?) OR
        (t.occurred_at = ? AND t.created_at = ? AND t.id < ?)
      )''');
      args.addAll([
        beforeOccurredAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeId,
      ]);
    }
    args.add(limit);
    return database.rawQuery('''
      SELECT t.*
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE ${clauses.join(' AND ')}
      ORDER BY t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', args);
  }

  Future<List<Map<String, Object?>>> listPage({
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    if (!hasCursor) {
      return database.query(
        'money_transactions',
        where: 'is_deleted = 0',
        orderBy: 'occurred_at DESC, created_at DESC, id DESC',
        limit: limit,
      );
    }
    return database.rawQuery('''
      SELECT * FROM money_transactions
      WHERE is_deleted = 0 AND (
        occurred_at < ? OR
        (occurred_at = ? AND created_at < ?) OR
        (occurred_at = ? AND created_at = ? AND id < ?)
      )
      ORDER BY occurred_at DESC, created_at DESC, id DESC
      LIMIT ?
    ''', [
      beforeOccurredAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeId,
      limit,
    ]);
  }

  /// A transfer is one logical row with source and destination accounts,
  /// so reports must exclude it from income and expense totals.
  Future<Map<String, Map<String, int>>> cashFlowTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT currency_code,
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COUNT(CASE WHEN kind = 'income' THEN 1 END) AS income_count,
        COUNT(CASE WHEN kind = 'expense' THEN 1 END) AS expense_count
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
      GROUP BY currency_code
      ORDER BY currency_code
    ''', [fromUtc, toUtc]);
    return {
      for (final row in rows)
        row['currency_code'] as String: {
          'income_minor': (row['income_minor'] as num).toInt(),
          'expense_minor': (row['expense_minor'] as num).toInt(),
          'income_count': (row['income_count'] as num).toInt(),
          'expense_count': (row['expense_count'] as num).toInt(),
        },
    };
  }

  /// Account-level activity for a date range. Every amount remains in the
  /// account/transaction currency; callers must not combine currency groups.
  Future<List<Map<String, Object?>>> accountActivityTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.name AS account_name,
        a.currency_code AS currency_code,
        COALESCE(SUM(CASE
          WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor,
        COUNT(t.id) AS transaction_count
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id, a.name, a.currency_code
      ORDER BY a.currency_code, a.name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT t.currency_code,
        t.category_id,
        COALESCE(c.name, 'Uncategorised') AS category_name,
        SUM(t.amount_minor) AS expense_minor,
        COUNT(*) AS transaction_count
      FROM money_transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.is_deleted = 0
        AND t.kind = 'expense'
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
      GROUP BY t.currency_code, t.category_id, c.name
      ORDER BY t.currency_code, expense_minor DESC,
        category_name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<Map<String, int>> cashFlowTotals({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN kind = 'transfer' THEN amount_minor ELSE 0 END), 0) AS transfer_minor
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
    ''', [fromUtc, toUtc]);
    return {
      'income_minor': (rows.first['income_minor'] as num).toInt(),
      'expense_minor': (rows.first['expense_minor'] as num).toInt(),
      'transfer_minor': (rows.first['transfer_minor'] as num).toInt(),
    };
  }

  /// Updates all user-editable financial links while preserving transaction kind.
  /// Every account/category reference is revalidated inside the same transaction.
  Future<void> updateFinancialDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
    required String accountId,
    required String? destinationAccountId,
    required String? categoryId,
  }) async {
    ensureOwner();
    if (amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }

    await database.transaction((txn) async {
      final existingRows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final existing = existingRows.first;
      final kind = existing['kind'] as String;
      final currency = existing['currency_code'] as String;

      final sourceRows = await txn.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [accountId],
        limit: 1,
      );
      if (sourceRows.isEmpty ||
          sourceRows.first['is_archived'] == 1 ||
          sourceRows.first['currency_code'] != currency) {
        throw StateError(
            'Select an active source account with matching currency.');
      }

      if (kind == 'transfer') {
        if (destinationAccountId == null ||
            destinationAccountId == accountId ||
            categoryId != null) {
          throw ArgumentError(
              'Transfer requires two different accounts and no category.');
        }
        final destinationRows = await txn.query(
          'accounts',
          columns: ['id', 'currency_code', 'is_archived'],
          where: 'id = ?',
          whereArgs: [destinationAccountId],
          limit: 1,
        );
        if (destinationRows.isEmpty ||
            destinationRows.first['is_archived'] == 1 ||
            destinationRows.first['currency_code'] != currency) {
          throw StateError(
              'Select an active destination account with matching currency.');
        }
      } else {
        if (destinationAccountId != null) {
          throw ArgumentError(
              'Income and expense cannot have a destination account.');
        }
        if (categoryId != null) {
          final categoryRows = await txn.query(
            'categories',
            columns: ['kind', 'is_archived'],
            where: 'id = ?',
            whereArgs: [categoryId],
            limit: 1,
          );
          if (categoryRows.isEmpty ||
              categoryRows.first['is_archived'] == 1 ||
              categoryRows.first['kind'] != kind) {
            throw StateError(
                'Select an active category matching the transaction type.');
          }
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {
          'amount_minor': amountMinor,
          'occurred_at': occurredAt,
          'note': note,
          'account_id': accountId,
          'destination_account_id': destinationAccountId,
          'category_id': categoryId,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('audit_events', {
        'id':
            'txn_${id}_financial_edit_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'financial_details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Updates editable transaction fields without changing its account/category links.
  /// Balance effects are recalculated from the updated row, never cached.
  Future<void> updateDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
  }) async {
    ensureOwner();
    if (amountMinor <= 0)
      throw ArgumentError('Transaction amount must be positive.');
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['is_deleted'] == 1) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'amount_minor': amountMinor,
            'occurred_at': occurredAt,
            'note': note,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_edited_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  Future<List<Map<String, Object?>>> listDeleted({
    int limit = 5000,
    String query = '',
  }) async {
    ensureOwner();
    final term = query.trim().toLowerCase();
    final pattern = '%$term%';
    return database.rawQuery('''
      SELECT t.*,
        (
          SELECT MAX(a.occurred_at)
          FROM audit_events a
          WHERE a.entity_type = 'transaction'
            AND a.entity_id = t.id
            AND a.action = 'soft_deleted'
        ) AS deleted_at
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE t.is_deleted = 1 AND (
        ? = '' OR
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ?
      )
      ORDER BY COALESCE(deleted_at, t.updated_at) DESC,
        t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', [
      term,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      limit.clamp(1, 5000),
    ]);
  }

  Future<void> restore(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] != 1) {
        throw StateError('Transaction is not in Bin.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'is_deleted': 0,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_restored_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'restored',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Assigns one active category to a compatible group of transactions.
  /// The whole update is rolled back if any row is invalid or ledger-controlled.
  Future<int> updateCategoryMany({
    required List<String> ids,
    required String categoryId,
  }) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError(
          'A bulk category update cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final categories = await txn.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('The selected category is unavailable.');
      }
      final categoryKind = categories.first['kind'] as String;
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'kind', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty || rows.first['is_deleted'] == 1) {
          throw StateError('A selected transaction is no longer active.');
        }
        if (rows.first['kind'] != categoryKind || categoryKind == 'transfer') {
          throw StateError(
              'The category does not match every selected transaction.');
        }
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'category_id': categoryId, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_category_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'category_updated',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  /// Creates a copy of an active, non-ledger transaction. Bank reference codes
  /// are intentionally not copied because they identify the original payment.
  Future<void> duplicate({
    required String originalId,
    required String newId,
  }) async {
    ensureOwner();
    if (newId.trim().isEmpty)
      throw ArgumentError('New transaction ID is required.');
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [originalId],
        limit: 1,
      );
      if (rows.isEmpty)
        throw StateError('The original transaction is unavailable.');
      await _ensureNotLedgerSettlementLinked(txn, originalId);
      final row = rows.first;
      final copy = MoneyTransactionRecord(
        id: newId,
        kind: row['kind'] as String,
        amountMinor: (row['amount_minor'] as num).toInt(),
        currencyCode: row['currency_code'] as String,
        occurredAt: row['occurred_at'] as String,
        accountId: row['account_id'] as String,
        categoryId: row['category_id'] as String?,
        destinationAccountId: row['destination_account_id'] as String?,
        note: row['note'] as String?,
        counterpartyName: row['counterparty_name'] as String?,
        referenceCode: null,
      );
      await _insertValidated(txn, copy, DateTime.now().toUtc());
      await txn.insert('audit_events', {
        'id': 'txn_${newId}_duplicated',
        'entity_type': 'transaction',
        'entity_id': newId,
        'action': 'duplicated',
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
        'details_json': jsonEncode({'source_transaction_id': originalId}),
      });
    });
  }

  /// Moves a selected group of active transactions to Bin atomically.
  /// If any item is ledger-settlement-linked, the whole batch is rejected.
  Future<int> softDeleteMany(List<String> ids) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError('A bulk delete cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty)
          throw StateError('A selected transaction no longer exists.');
        if (rows.first['is_deleted'] == 1) continue;
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'is_deleted': 1, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'soft_deleted',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  Future<void> softDelete(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] == 1) return;
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {'is_deleted': 1, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      final auditId =
          'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}';
      await txn.insert('audit_events', {
        'id': auditId,
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'soft_deleted',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }
}

/// Profile-scoped bank-SMS import attempt history. Successful rows are
/// committed atomically with their transactions; failed rows contain only
/// aggregate counts and a generic failure code, never SMS or financial data.
final class BankSmsImportHistoryRepository extends _ProfileRepository {
  BankSmsImportHistoryRepository(super.profileId, super.database);

  Future<void> recordFailure({
    required String batchId,
    required int detectedCount,
    required int selectedCount,
    required int duplicateCount,
    required int invalidCount,
  }) async {
    ensureOwner();
    if (batchId.trim().isEmpty ||
        [detectedCount, selectedCount, duplicateCount, invalidCount]
            .any((value) => value < 0)) {
      throw ArgumentError('Invalid SMS import failure summary.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      await txn.insert('audit_events', {
        'id': 'sms_import_failed_$batchId',
        'entity_type': 'bank_sms_import_batch',
        'entity_id': batchId,
        'action': 'failed',
        'occurred_at': now,
        // Metadata-only by design. Do not add SMS bodies or financial fields.
        'details_json': jsonEncode({
          'detected_count': detectedCount,
          'selected_count': selectedCount,
          'duplicate_count': duplicateCount,
          'invalid_count': invalidCount,
          'failure_code': 'atomic_batch_save_failed',
        }),
      });
    });
  }

  Future<List<Map<String, Object?>>> list({int limit = 20}) async {
    ensureOwner();
    if (limit < 1 || limit > 100) {
      throw ArgumentError('History limit must be between 1 and 100.');
    }
    return database.query(
      'audit_events',
      columns: ['id', 'entity_id', 'action', 'occurred_at', 'details_json'],
      where: "entity_type = ? AND action IN (?, ?)",
      whereArgs: ['bank_sms_import_batch', 'imported', 'failed'],
      orderBy: 'occurred_at DESC, id DESC',
      limit: limit,
    );
  }
}
).hasMatch(account.currencyCode)) {
      throw ArgumentError.value(
        account.currencyCode,
        'currencyCode',
        'Currency code must be exactly three uppercase ASCII letters.',
      );
    }
    final last4 = _normalizeLast4(account.accountLast4);
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('accounts', {
      'id': id,
      'name': name,
      'account_type': account.type,
      'account_last4': last4,
      'currency_code': account.currencyCode,
      'opening_balance_minor': account.openingBalanceMinor,
      'created_at': now,
      'updated_at': now,
    });
  }

  String? _normalizeLast4(String? value) {
    final clean = value?.trim();
    if (clean == null || clean.isEmpty) return null;
    if (!RegExp(r'^\d{4}$').hasMatch(clean)) {
      throw ArgumentError(
          'Bank account suffix must contain exactly four digits.');
    }
    return clean;
  }

  Future<void> updateAccountLast4(String id, String? last4) async {
    ensureOwner();
    await database.update(
      'accounts',
      {
        'account_last4': _normalizeLast4(last4),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'accounts',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'name COLLATE NOCASE ASC',
    );
  }

  Future<AccountBalance> balance(String accountId) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.id = ?
      GROUP BY a.id
    ''', [accountId]);
    if (rows.isEmpty) throw StateError('Account not found in this profile.');
    final row = rows.first;
    int value(String key) => (row[key] as num).toInt();
    return AccountBalance(
      accountId: row['account_id'] as String,
      currencyCode: row['currency_code'] as String,
      openingBalanceMinor: value('opening_balance_minor'),
      incomeMinor: value('income_minor'),
      expenseMinor: value('expense_minor'),
      transferInMinor: value('transfer_in_minor'),
      transferOutMinor: value('transfer_out_minor'),
    );
  }

  Future<List<AccountBalance>> allBalances() async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id
      ORDER BY a.name COLLATE NOCASE ASC
    ''');
    int value(Map<String, Object?> row, String key) =>
        (row[key] as num).toInt();
    return rows
        .map((row) => AccountBalance(
              accountId: row['account_id'] as String,
              currencyCode: row['currency_code'] as String,
              openingBalanceMinor: value(row, 'opening_balance_minor'),
              incomeMinor: value(row, 'income_minor'),
              expenseMinor: value(row, 'expense_minor'),
              transferInMinor: value(row, 'transfer_in_minor'),
              transferOutMinor: value(row, 'transfer_out_minor'),
            ))
        .toList();
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Account name is required.');
    await database.update(
      'accounts',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final accounts = await txn.query(
        'accounts',
        columns: ['id', 'is_archived'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (accounts.isEmpty || accounts.first['is_archived'] == 1) {
        throw StateError('Active account not found.');
      }
      final recurring = await txn.query(
        'recurring_rules',
        columns: ['id'],
        where:
            'is_active = 1 AND (account_id = ? OR destination_account_id = ?)',
        whereArgs: [id, id],
        limit: 1,
      );
      if (recurring.isNotEmpty) {
        throw StateError(
          'Pause or delete active recurring reminders using this account before archiving it.',
        );
      }
      await txn.update(
        'accounts',
        {
          'is_archived': 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ? AND is_archived = 0',
        whereArgs: [id],
      );
    });
  }
}

final class CategoryRepository extends _ProfileRepository {
  CategoryRepository(super.profileId, super.database);

  Future<void> create(CategoryRecord category) async {
    ensureOwner();
    final id = category.id.trim();
    final name = category.name.trim();
    if (id.isEmpty) throw ArgumentError('Category ID is required.');
    if (name.isEmpty) throw ArgumentError('Category name is required.');
    if (category.kind != 'income' && category.kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }

    if (category.parentId != null) {
      final parents = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived', 'parent_id'],
        where: 'id = ?',
        whereArgs: [category.parentId],
        limit: 1,
      );
      if (parents.isEmpty ||
          parents.first['is_archived'] == 1 ||
          parents.first['kind'] != category.kind ||
          parents.first['parent_id'] != null) {
        throw StateError(
            'Subcategory parent must be an active top-level category of the same type.');
      }
    }

    // Avoid duplicate active names within the same category tree. Compare
    // case-insensitively and trim input so UI and repository enforce one rule.
    final sameName = await database.query(
      'categories',
      columns: ['id', 'parent_id'],
      where: 'kind = ? AND is_archived = 0 AND name = ? COLLATE NOCASE',
      whereArgs: [category.kind, name],
    );
    if (sameName.any((row) => row['parent_id'] == category.parentId)) {
      throw StateError('An active category with this name already exists here.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('categories', {
      'id': id,
      'name': name,
      'kind': category.kind,
      'parent_id': category.parentId,
      'icon_code_point': category.iconCodePoint,
      'color_argb': category.colorArgb,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> listAll({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'categories',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'kind, parent_id, name COLLATE NOCASE',
    );
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name is required.');
    await database.update(
      'categories',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    final children = await database.query(
      'categories',
      columns: ['id'],
      where: 'parent_id = ? AND is_archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (children.isNotEmpty) {
      throw StateError('Archive or move the subcategories first.');
    }
    final used = await database.query(
      'money_transactions',
      columns: ['id'],
      where: 'category_id = ? AND is_deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (used.isNotEmpty) {
      throw StateError(
          'This category is used by transactions. Keep it for history instead of archiving it.');
    }
    final recurring = await database.query(
      'recurring_rules',
      columns: ['id'],
      where: 'category_id = ? AND is_active = 1',
      whereArgs: [id],
      limit: 1,
    );
    if (recurring.isNotEmpty) {
      throw StateError(
        'Pause or delete active recurring reminders using this category before archiving it.',
      );
    }
    await database.update(
      'categories',
      {
        'is_archived': 1,
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list(String kind) {
    ensureOwner();
    if (kind != 'income' && kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }
    return database.query(
      'categories',
      where: 'kind = ? AND is_archived = 0',
      whereArgs: [kind],
      orderBy: 'parent_id, name COLLATE NOCASE',
    );
  }
}

final class BudgetRepository extends _ProfileRepository {
  BudgetRepository(super.profileId, super.database);

  Future<void> create({
    required String id,
    required String name,
    required String periodType,
    required String periodStart,
    required String periodEnd,
    required int amountMinor,
    String currencyCode = 'INR',
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(currencyCode, 'currencyCode',
          'Expected a three-letter uppercase currency code.');
    }
    if (!{'weekly', 'monthly', 'yearly'}.contains(periodType)) {
      throw ArgumentError('Unsupported budget period.');
    }
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (periodEnd.compareTo(periodStart) <= 0) {
      throw ArgumentError('Budget end must be after its start.');
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('budgets', {
      'id': id,
      'name': name.trim(),
      'period_type': periodType,
      'period_start': periodStart,
      'period_end': periodEnd,
      'amount_minor': amountMinor,
      'currency_code': currencyCode,
      'category_id': categoryId,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'budgets',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'period_start DESC, name COLLATE NOCASE ASC',
    );
  }

  Future<int> spentMinor(Map<String, Object?> budget) async {
    ensureOwner();
    final categoryId = budget['category_id'] as String?;
    final rows = await database.rawQuery("""
      SELECT COALESCE(SUM(amount_minor), 0) AS spent_minor
      FROM money_transactions
      WHERE is_deleted = 0
        AND kind = 'expense'
        AND currency_code = ?
        AND occurred_at >= ?
        AND occurred_at < ?
        AND (? IS NULL OR category_id = ?)
    """, [
      (budget['currency_code'] as String?) ?? 'INR',
      budget['period_start'],
      budget['period_end'],
      categoryId,
      categoryId,
    ]);
    return (rows.first['spent_minor'] as num).toInt();
  }

  Future<void> updateDetails({
    required String id,
    required String name,
    required int amountMinor,
    String? currencyCode,
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (currencyCode != null && !RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Expected a three-letter uppercase currency code.',
      );
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final values = <String, Object?>{
      'name': name.trim(),
      'amount_minor': amountMinor,
      'category_id': categoryId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (currencyCode != null) values['currency_code'] = currencyCode;
    final changed = await database.update(
      'budgets',
      values,
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw StateError('Budget was not found or is archived.');
    }
  }

  Future<void> setArchived(String id, bool archived) async {
    ensureOwner();
    await database.update(
      'budgets',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) => setArchived(id, true);
}

final class TransactionRepository extends _ProfileRepository {
  TransactionRepository(super.profileId, super.database);

  /// Ledger settlement finance rows are controlled by LedgerRepository.
  /// Generic transaction edits/deletes would otherwise desynchronize the
  /// settlement amount, account movement, or reversal lifecycle.
  Future<void> _ensureNotLedgerSettlementLinked(
    ProfileDatabaseHandle executor,
    String transactionId,
  ) async {
    final links = await executor.rawQuery('''
      SELECT s.id
      FROM ledger_settlements s
      LEFT JOIN money_transactions reversal
        ON reversal.reference_code = 'ledger-reversal:' || s.id
      WHERE s.transaction_id = ? OR reversal.id = ?
      LIMIT 1
    ''', [transactionId, transactionId]);
    if (links.isNotEmpty) {
      throw StateError(
        'This transaction belongs to a ledger settlement. Edit or reverse it from Ledger.',
      );
    }
  }

  Future<void> create(MoneyTransactionRecord transaction) async {
    await createMany([transaction]);
  }

  /// Inserts a group of transactions atomically. If any row fails validation,
  /// uniqueness, foreign-key, or audit-event insertion, the database rolls
  /// back the entire batch. Importers should use this instead of repeated
  /// [create] calls when partial imports would be misleading.
  void _validateTransactionShape(MoneyTransactionRecord transaction) {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }
  }

  Future<void> createMany(
    List<MoneyTransactionRecord> transactions, {
    Map<String, Object?>? importSummary,
  }) async {
    ensureOwner();
    if (transactions.isEmpty) return;
    if (transactions.length > 5000) {
      throw ArgumentError('A transaction batch cannot exceed 5,000 rows.');
    }

    // Reject malformed transaction shapes before opening a database
    // transaction. Account/category existence and uniqueness remain checked
    // inside the transaction to avoid races between validation and insert.
    for (final transaction in transactions) {
      _validateTransactionShape(transaction);
    }

    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final createdAt = DateTime.now().toUtc();
      for (final transaction in transactions) {
        await _insertValidated(txn, transaction, createdAt);
      }
      if (importSummary != null) {
        final batchId = (importSummary['batch_id'] as String?)?.trim();
        if (batchId == null || batchId.isEmpty) {
          throw ArgumentError('Import batch ID is required.');
        }
        await txn.insert('audit_events', {
          'id': 'sms_import_$batchId',
          'entity_type': 'bank_sms_import_batch',
          'entity_id': batchId,
          'action': 'imported',
          'occurred_at': createdAt.toIso8601String(),
          'details_json': jsonEncode(importSummary),
        });
      }
    });
  }

  Future<void> _insertValidated(
    ProfileDatabaseHandle executor,
    MoneyTransactionRecord transaction,
    DateTime createdAt,
  ) async {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    final referenceCode = transaction.referenceCode?.trim();
    if (referenceCode != null && referenceCode.isNotEmpty) {
      final duplicateReference = await executor.rawQuery('''
        SELECT id FROM money_transactions
        WHERE is_deleted = 0 AND UPPER(TRIM(reference_code)) = UPPER(?)
        LIMIT 1
      ''', [referenceCode]);
      if (duplicateReference.isNotEmpty) {
        throw StateError(
            'A transaction with this bank reference already exists.');
      }
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }

    final existingRows = await executor.query(
      'money_transactions',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [transaction.id],
      limit: 1,
    );
    if (existingRows.isNotEmpty) {
      throw StateError('Transaction ID already exists.');
    }

    final sourceRows = await executor.query(
      'accounts',
      columns: ['id', 'currency_code', 'is_archived'],
      where: 'id = ?',
      whereArgs: [transaction.accountId],
      limit: 1,
    );
    if (sourceRows.isEmpty || sourceRows.first['is_archived'] == 1) {
      throw StateError('Source account does not exist or is archived.');
    }
    if (sourceRows.first['currency_code'] != transaction.currencyCode) {
      throw StateError(
          'Transaction currency must match the source account currency.');
    }

    if (transaction.kind == 'transfer') {
      final destinationRows = await executor.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.destinationAccountId],
        limit: 1,
      );
      if (destinationRows.isEmpty ||
          destinationRows.first['is_archived'] == 1) {
        throw StateError('Destination account does not exist or is archived.');
      }
      if (destinationRows.first['currency_code'] != transaction.currencyCode) {
        throw StateError('Transfer accounts must use the same currency.');
      }
    }

    if (transaction.categoryId != null) {
      final categories = await executor.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('Category does not exist or is archived.');
      }
      if (categories.first['kind'] != transaction.kind) {
        throw StateError('Category type does not match transaction type.');
      }
    }

    final createdAtIso = createdAt.toIso8601String();
    await executor.insert('money_transactions', transaction.toMap(createdAt));
    await executor.insert('audit_events', {
      'id': 'txn_${transaction.id}',
      'entity_type': 'transaction',
      'entity_id': transaction.id,
      'action': 'created',
      'occurred_at': createdAtIso,
      'details_json': null,
    });
  }

  Future<List<Map<String, Object?>>> list({
    String? kind,
    String? accountId,
    String? categoryId,
    String? fromUtc,
    String? toUtc,
    int limit = 500,
  }) async {
    ensureOwner();
    final clauses = <String>['is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null) {
      clauses.add('kind = ?');
      args.add(kind);
    }
    if (accountId != null) {
      clauses.add('(account_id = ? OR destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null) {
      clauses.add('category_id = ?');
      args.add(categoryId);
    }
    if (fromUtc != null) {
      clauses.add('occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('occurred_at < ?');
      args.add(toUtc);
    }
    return database.query(
      'money_transactions',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'occurred_at DESC, created_at DESC, id DESC',
      limit: limit.clamp(1, 5000),
    );
  }

  /// Loads one stable page of transaction history using a descending keyset cursor.
  /// The cursor is the final row from the previous page, avoiding OFFSET scans and
  /// preventing duplicates when older pages are appended.
  /// Searches and filters the complete transaction table before paging.
  /// Search spans transaction text, both account names, category, kind,
  /// currency, reference and counterparty fields.
  Future<List<Map<String, Object?>>> searchPage({
    String? kind,
    String? accountId,
    String? categoryId,
    String? currencyCode,
    String? fromUtc,
    String? toUtc,
    int? minAmountMinor,
    int? maxAmountMinor,
    String query = '',
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    final clauses = <String>['t.is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null && kind != 'all') {
      clauses.add('t.kind = ?');
      args.add(kind);
    }
    if (accountId != null && accountId != 'all') {
      clauses.add('(t.account_id = ? OR t.destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null && categoryId != 'all') {
      clauses.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (currencyCode != null && currencyCode != 'all') {
      if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
        throw ArgumentError.value(currencyCode, 'currencyCode',
            'Expected a three-letter uppercase currency code.');
      }
      clauses.add('t.currency_code = ?');
      args.add(currencyCode);
    }
    if ((minAmountMinor != null || maxAmountMinor != null) &&
        (currencyCode == null || currencyCode == 'all')) {
      throw ArgumentError('Amount bounds require one selected currency.');
    }
    if (fromUtc != null) {
      clauses.add('t.occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('t.occurred_at < ?');
      args.add(toUtc);
    }
    if (minAmountMinor != null) {
      clauses.add('t.amount_minor >= ?');
      args.add(minAmountMinor);
    }
    if (maxAmountMinor != null) {
      clauses.add('t.amount_minor <= ?');
      args.add(maxAmountMinor);
    }
    final term = query.trim();
    if (term.isNotEmpty) {
      final pattern = '%${term.toLowerCase()}%';
      clauses.add('''(
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ?
      )''');
      args.addAll(List<Object?>.filled(9, pattern));
    }
    if (hasCursor) {
      clauses.add('''(
        t.occurred_at < ? OR
        (t.occurred_at = ? AND t.created_at < ?) OR
        (t.occurred_at = ? AND t.created_at = ? AND t.id < ?)
      )''');
      args.addAll([
        beforeOccurredAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeId,
      ]);
    }
    args.add(limit);
    return database.rawQuery('''
      SELECT t.*
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE ${clauses.join(' AND ')}
      ORDER BY t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', args);
  }

  Future<List<Map<String, Object?>>> listPage({
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    if (!hasCursor) {
      return database.query(
        'money_transactions',
        where: 'is_deleted = 0',
        orderBy: 'occurred_at DESC, created_at DESC, id DESC',
        limit: limit,
      );
    }
    return database.rawQuery('''
      SELECT * FROM money_transactions
      WHERE is_deleted = 0 AND (
        occurred_at < ? OR
        (occurred_at = ? AND created_at < ?) OR
        (occurred_at = ? AND created_at = ? AND id < ?)
      )
      ORDER BY occurred_at DESC, created_at DESC, id DESC
      LIMIT ?
    ''', [
      beforeOccurredAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeId,
      limit,
    ]);
  }

  /// A transfer is one logical row with source and destination accounts,
  /// so reports must exclude it from income and expense totals.
  Future<Map<String, Map<String, int>>> cashFlowTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT currency_code,
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COUNT(CASE WHEN kind = 'income' THEN 1 END) AS income_count,
        COUNT(CASE WHEN kind = 'expense' THEN 1 END) AS expense_count
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
      GROUP BY currency_code
      ORDER BY currency_code
    ''', [fromUtc, toUtc]);
    return {
      for (final row in rows)
        row['currency_code'] as String: {
          'income_minor': (row['income_minor'] as num).toInt(),
          'expense_minor': (row['expense_minor'] as num).toInt(),
          'income_count': (row['income_count'] as num).toInt(),
          'expense_count': (row['expense_count'] as num).toInt(),
        },
    };
  }

  /// Account-level activity for a date range. Every amount remains in the
  /// account/transaction currency; callers must not combine currency groups.
  Future<List<Map<String, Object?>>> accountActivityTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.name AS account_name,
        a.currency_code AS currency_code,
        COALESCE(SUM(CASE
          WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor,
        COUNT(t.id) AS transaction_count
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id, a.name, a.currency_code
      ORDER BY a.currency_code, a.name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT t.currency_code,
        t.category_id,
        COALESCE(c.name, 'Uncategorised') AS category_name,
        SUM(t.amount_minor) AS expense_minor,
        COUNT(*) AS transaction_count
      FROM money_transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.is_deleted = 0
        AND t.kind = 'expense'
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
      GROUP BY t.currency_code, t.category_id, c.name
      ORDER BY t.currency_code, expense_minor DESC,
        category_name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<Map<String, int>> cashFlowTotals({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN kind = 'transfer' THEN amount_minor ELSE 0 END), 0) AS transfer_minor
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
    ''', [fromUtc, toUtc]);
    return {
      'income_minor': (rows.first['income_minor'] as num).toInt(),
      'expense_minor': (rows.first['expense_minor'] as num).toInt(),
      'transfer_minor': (rows.first['transfer_minor'] as num).toInt(),
    };
  }

  /// Updates all user-editable financial links while preserving transaction kind.
  /// Every account/category reference is revalidated inside the same transaction.
  Future<void> updateFinancialDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
    required String accountId,
    required String? destinationAccountId,
    required String? categoryId,
  }) async {
    ensureOwner();
    if (amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }

    await database.transaction((txn) async {
      final existingRows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final existing = existingRows.first;
      final kind = existing['kind'] as String;
      final currency = existing['currency_code'] as String;

      final sourceRows = await txn.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [accountId],
        limit: 1,
      );
      if (sourceRows.isEmpty ||
          sourceRows.first['is_archived'] == 1 ||
          sourceRows.first['currency_code'] != currency) {
        throw StateError(
            'Select an active source account with matching currency.');
      }

      if (kind == 'transfer') {
        if (destinationAccountId == null ||
            destinationAccountId == accountId ||
            categoryId != null) {
          throw ArgumentError(
              'Transfer requires two different accounts and no category.');
        }
        final destinationRows = await txn.query(
          'accounts',
          columns: ['id', 'currency_code', 'is_archived'],
          where: 'id = ?',
          whereArgs: [destinationAccountId],
          limit: 1,
        );
        if (destinationRows.isEmpty ||
            destinationRows.first['is_archived'] == 1 ||
            destinationRows.first['currency_code'] != currency) {
          throw StateError(
              'Select an active destination account with matching currency.');
        }
      } else {
        if (destinationAccountId != null) {
          throw ArgumentError(
              'Income and expense cannot have a destination account.');
        }
        if (categoryId != null) {
          final categoryRows = await txn.query(
            'categories',
            columns: ['kind', 'is_archived'],
            where: 'id = ?',
            whereArgs: [categoryId],
            limit: 1,
          );
          if (categoryRows.isEmpty ||
              categoryRows.first['is_archived'] == 1 ||
              categoryRows.first['kind'] != kind) {
            throw StateError(
                'Select an active category matching the transaction type.');
          }
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {
          'amount_minor': amountMinor,
          'occurred_at': occurredAt,
          'note': note,
          'account_id': accountId,
          'destination_account_id': destinationAccountId,
          'category_id': categoryId,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('audit_events', {
        'id':
            'txn_${id}_financial_edit_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'financial_details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Updates editable transaction fields without changing its account/category links.
  /// Balance effects are recalculated from the updated row, never cached.
  Future<void> updateDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
  }) async {
    ensureOwner();
    if (amountMinor <= 0)
      throw ArgumentError('Transaction amount must be positive.');
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['is_deleted'] == 1) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'amount_minor': amountMinor,
            'occurred_at': occurredAt,
            'note': note,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_edited_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  Future<List<Map<String, Object?>>> listDeleted({
    int limit = 5000,
    String query = '',
  }) async {
    ensureOwner();
    final term = query.trim().toLowerCase();
    final pattern = '%$term%';
    return database.rawQuery('''
      SELECT t.*,
        (
          SELECT MAX(a.occurred_at)
          FROM audit_events a
          WHERE a.entity_type = 'transaction'
            AND a.entity_id = t.id
            AND a.action = 'soft_deleted'
        ) AS deleted_at
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE t.is_deleted = 1 AND (
        ? = '' OR
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ?
      )
      ORDER BY COALESCE(deleted_at, t.updated_at) DESC,
        t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', [
      term,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      limit.clamp(1, 5000),
    ]);
  }

  Future<void> restore(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] != 1) {
        throw StateError('Transaction is not in Bin.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'is_deleted': 0,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_restored_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'restored',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Assigns one active category to a compatible group of transactions.
  /// The whole update is rolled back if any row is invalid or ledger-controlled.
  Future<int> updateCategoryMany({
    required List<String> ids,
    required String categoryId,
  }) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError(
          'A bulk category update cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final categories = await txn.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('The selected category is unavailable.');
      }
      final categoryKind = categories.first['kind'] as String;
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'kind', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty || rows.first['is_deleted'] == 1) {
          throw StateError('A selected transaction is no longer active.');
        }
        if (rows.first['kind'] != categoryKind || categoryKind == 'transfer') {
          throw StateError(
              'The category does not match every selected transaction.');
        }
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'category_id': categoryId, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_category_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'category_updated',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  /// Creates a copy of an active, non-ledger transaction. Bank reference codes
  /// are intentionally not copied because they identify the original payment.
  Future<void> duplicate({
    required String originalId,
    required String newId,
  }) async {
    ensureOwner();
    if (newId.trim().isEmpty)
      throw ArgumentError('New transaction ID is required.');
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [originalId],
        limit: 1,
      );
      if (rows.isEmpty)
        throw StateError('The original transaction is unavailable.');
      await _ensureNotLedgerSettlementLinked(txn, originalId);
      final row = rows.first;
      final copy = MoneyTransactionRecord(
        id: newId,
        kind: row['kind'] as String,
        amountMinor: (row['amount_minor'] as num).toInt(),
        currencyCode: row['currency_code'] as String,
        occurredAt: row['occurred_at'] as String,
        accountId: row['account_id'] as String,
        categoryId: row['category_id'] as String?,
        destinationAccountId: row['destination_account_id'] as String?,
        note: row['note'] as String?,
        counterpartyName: row['counterparty_name'] as String?,
        referenceCode: null,
      );
      await _insertValidated(txn, copy, DateTime.now().toUtc());
      await txn.insert('audit_events', {
        'id': 'txn_${newId}_duplicated',
        'entity_type': 'transaction',
        'entity_id': newId,
        'action': 'duplicated',
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
        'details_json': jsonEncode({'source_transaction_id': originalId}),
      });
    });
  }

  /// Moves a selected group of active transactions to Bin atomically.
  /// If any item is ledger-settlement-linked, the whole batch is rejected.
  Future<int> softDeleteMany(List<String> ids) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError('A bulk delete cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty)
          throw StateError('A selected transaction no longer exists.');
        if (rows.first['is_deleted'] == 1) continue;
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'is_deleted': 1, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'soft_deleted',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  Future<void> softDelete(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] == 1) return;
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {'is_deleted': 1, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      final auditId =
          'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}';
      await txn.insert('audit_events', {
        'id': auditId,
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'soft_deleted',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }
}

/// Profile-scoped bank-SMS import attempt history. Successful rows are
/// committed atomically with their transactions; failed rows contain only
/// aggregate counts and a generic failure code, never SMS or financial data.
final class BankSmsImportHistoryRepository extends _ProfileRepository {
  BankSmsImportHistoryRepository(super.profileId, super.database);

  Future<void> recordFailure({
    required String batchId,
    required int detectedCount,
    required int selectedCount,
    required int duplicateCount,
    required int invalidCount,
  }) async {
    ensureOwner();
    if (batchId.trim().isEmpty ||
        [detectedCount, selectedCount, duplicateCount, invalidCount]
            .any((value) => value < 0)) {
      throw ArgumentError('Invalid SMS import failure summary.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      await txn.insert('audit_events', {
        'id': 'sms_import_failed_$batchId',
        'entity_type': 'bank_sms_import_batch',
        'entity_id': batchId,
        'action': 'failed',
        'occurred_at': now,
        // Metadata-only by design. Do not add SMS bodies or financial fields.
        'details_json': jsonEncode({
          'detected_count': detectedCount,
          'selected_count': selectedCount,
          'duplicate_count': duplicateCount,
          'invalid_count': invalidCount,
          'failure_code': 'atomic_batch_save_failed',
        }),
      });
    });
  }

  Future<List<Map<String, Object?>>> list({int limit = 20}) async {
    ensureOwner();
    if (limit < 1 || limit > 100) {
      throw ArgumentError('History limit must be between 1 and 100.');
    }
    return database.query(
      'audit_events',
      columns: ['id', 'entity_id', 'action', 'occurred_at', 'details_json'],
      where: "entity_type = ? AND action IN (?, ?)",
      whereArgs: ['bank_sms_import_batch', 'imported', 'failed'],
      orderBy: 'occurred_at DESC, id DESC',
      limit: limit,
    );
  }
}
).hasMatch(account.currencyCode)) {
      throw ArgumentError.value(
        account.currencyCode,
        'currencyCode',
        'Currency code must be exactly three uppercase ASCII letters.',
      );
    }
    final normalizedLast4 = _normalizeLast4(account.accountLast4);
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('accounts', {
      'id': id,
      'name': name,
      'account_type': account.type,
      'account_last4': normalizedLast4,
      'currency_code': account.currencyCode,
      'opening_balance_minor': account.openingBalanceMinor,
      'created_at': now,
      'updated_at': now,
    });
  }

  String? _normalizeLast4(String? value) {
    final clean = value?.trim();
    if (clean == null || clean.isEmpty) return null;
    if (!RegExp(r'^\d{4}$').hasMatch(clean)) {
      throw ArgumentError(
          'Bank account suffix must contain exactly four digits.');
    }
    return clean;
  }

  Future<void> updateAccountLast4(String id, String? last4) async {
    ensureOwner();
    await database.update(
      'accounts',
      {
        'account_last4': _normalizeLast4(last4),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'accounts',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'name COLLATE NOCASE ASC',
    );
  }

  Future<AccountBalance> balance(String accountId) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.id = ?
      GROUP BY a.id
    ''', [accountId]);
    if (rows.isEmpty) throw StateError('Account not found in this profile.');
    final row = rows.first;
    int value(String key) => (row[key] as num).toInt();
    return AccountBalance(
      accountId: row['account_id'] as String,
      currencyCode: row['currency_code'] as String,
      openingBalanceMinor: value('opening_balance_minor'),
      incomeMinor: value('income_minor'),
      expenseMinor: value('expense_minor'),
      transferInMinor: value('transfer_in_minor'),
      transferOutMinor: value('transfer_out_minor'),
    );
  }

  Future<List<AccountBalance>> allBalances() async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id
      ORDER BY a.name COLLATE NOCASE ASC
    ''');
    int value(Map<String, Object?> row, String key) =>
        (row[key] as num).toInt();
    return rows
        .map((row) => AccountBalance(
              accountId: row['account_id'] as String,
              currencyCode: row['currency_code'] as String,
              openingBalanceMinor: value(row, 'opening_balance_minor'),
              incomeMinor: value(row, 'income_minor'),
              expenseMinor: value(row, 'expense_minor'),
              transferInMinor: value(row, 'transfer_in_minor'),
              transferOutMinor: value(row, 'transfer_out_minor'),
            ))
        .toList();
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Account name is required.');
    await database.update(
      'accounts',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final accounts = await txn.query(
        'accounts',
        columns: ['id', 'is_archived'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (accounts.isEmpty || accounts.first['is_archived'] == 1) {
        throw StateError('Active account not found.');
      }
      final recurring = await txn.query(
        'recurring_rules',
        columns: ['id'],
        where:
            'is_active = 1 AND (account_id = ? OR destination_account_id = ?)',
        whereArgs: [id, id],
        limit: 1,
      );
      if (recurring.isNotEmpty) {
        throw StateError(
          'Pause or delete active recurring reminders using this account before archiving it.',
        );
      }
      await txn.update(
        'accounts',
        {
          'is_archived': 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ? AND is_archived = 0',
        whereArgs: [id],
      );
    });
  }
}

final class CategoryRepository extends _ProfileRepository {
  CategoryRepository(super.profileId, super.database);

  Future<void> create(CategoryRecord category) async {
    ensureOwner();
    final id = category.id.trim();
    final name = category.name.trim();
    if (id.isEmpty) throw ArgumentError('Category ID is required.');
    if (name.isEmpty) throw ArgumentError('Category name is required.');
    if (category.kind != 'income' && category.kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }

    if (category.parentId != null) {
      final parents = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived', 'parent_id'],
        where: 'id = ?',
        whereArgs: [category.parentId],
        limit: 1,
      );
      if (parents.isEmpty ||
          parents.first['is_archived'] == 1 ||
          parents.first['kind'] != category.kind ||
          parents.first['parent_id'] != null) {
        throw StateError(
            'Subcategory parent must be an active top-level category of the same type.');
      }
    }

    // Avoid duplicate active names within the same category tree. Compare
    // case-insensitively and trim input so UI and repository enforce one rule.
    final sameName = await database.query(
      'categories',
      columns: ['id', 'parent_id'],
      where: 'kind = ? AND is_archived = 0 AND name = ? COLLATE NOCASE',
      whereArgs: [category.kind, name],
    );
    if (sameName.any((row) => row['parent_id'] == category.parentId)) {
      throw StateError('An active category with this name already exists here.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('categories', {
      'id': id,
      'name': name,
      'kind': category.kind,
      'parent_id': category.parentId,
      'icon_code_point': category.iconCodePoint,
      'color_argb': category.colorArgb,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> listAll({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'categories',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'kind, parent_id, name COLLATE NOCASE',
    );
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name is required.');
    await database.update(
      'categories',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    final children = await database.query(
      'categories',
      columns: ['id'],
      where: 'parent_id = ? AND is_archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (children.isNotEmpty) {
      throw StateError('Archive or move the subcategories first.');
    }
    final used = await database.query(
      'money_transactions',
      columns: ['id'],
      where: 'category_id = ? AND is_deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (used.isNotEmpty) {
      throw StateError(
          'This category is used by transactions. Keep it for history instead of archiving it.');
    }
    final recurring = await database.query(
      'recurring_rules',
      columns: ['id'],
      where: 'category_id = ? AND is_active = 1',
      whereArgs: [id],
      limit: 1,
    );
    if (recurring.isNotEmpty) {
      throw StateError(
        'Pause or delete active recurring reminders using this category before archiving it.',
      );
    }
    await database.update(
      'categories',
      {
        'is_archived': 1,
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list(String kind) {
    ensureOwner();
    if (kind != 'income' && kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }
    return database.query(
      'categories',
      where: 'kind = ? AND is_archived = 0',
      whereArgs: [kind],
      orderBy: 'parent_id, name COLLATE NOCASE',
    );
  }
}

final class BudgetRepository extends _ProfileRepository {
  BudgetRepository(super.profileId, super.database);

  Future<void> create({
    required String id,
    required String name,
    required String periodType,
    required String periodStart,
    required String periodEnd,
    required int amountMinor,
    String currencyCode = 'INR',
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(currencyCode, 'currencyCode',
          'Expected a three-letter uppercase currency code.');
    }
    if (!{'weekly', 'monthly', 'yearly'}.contains(periodType)) {
      throw ArgumentError('Unsupported budget period.');
    }
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (periodEnd.compareTo(periodStart) <= 0) {
      throw ArgumentError('Budget end must be after its start.');
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('budgets', {
      'id': id,
      'name': name.trim(),
      'period_type': periodType,
      'period_start': periodStart,
      'period_end': periodEnd,
      'amount_minor': amountMinor,
      'currency_code': currencyCode,
      'category_id': categoryId,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'budgets',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'period_start DESC, name COLLATE NOCASE ASC',
    );
  }

  Future<int> spentMinor(Map<String, Object?> budget) async {
    ensureOwner();
    final categoryId = budget['category_id'] as String?;
    final rows = await database.rawQuery("""
      SELECT COALESCE(SUM(amount_minor), 0) AS spent_minor
      FROM money_transactions
      WHERE is_deleted = 0
        AND kind = 'expense'
        AND currency_code = ?
        AND occurred_at >= ?
        AND occurred_at < ?
        AND (? IS NULL OR category_id = ?)
    """, [
      (budget['currency_code'] as String?) ?? 'INR',
      budget['period_start'],
      budget['period_end'],
      categoryId,
      categoryId,
    ]);
    return (rows.first['spent_minor'] as num).toInt();
  }

  Future<void> updateDetails({
    required String id,
    required String name,
    required int amountMinor,
    String? currencyCode,
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (currencyCode != null && !RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Expected a three-letter uppercase currency code.',
      );
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final values = <String, Object?>{
      'name': name.trim(),
      'amount_minor': amountMinor,
      'category_id': categoryId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (currencyCode != null) values['currency_code'] = currencyCode;
    final changed = await database.update(
      'budgets',
      values,
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw StateError('Budget was not found or is archived.');
    }
  }

  Future<void> setArchived(String id, bool archived) async {
    ensureOwner();
    await database.update(
      'budgets',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) => setArchived(id, true);
}

final class TransactionRepository extends _ProfileRepository {
  TransactionRepository(super.profileId, super.database);

  /// Ledger settlement finance rows are controlled by LedgerRepository.
  /// Generic transaction edits/deletes would otherwise desynchronize the
  /// settlement amount, account movement, or reversal lifecycle.
  Future<void> _ensureNotLedgerSettlementLinked(
    ProfileDatabaseHandle executor,
    String transactionId,
  ) async {
    final links = await executor.rawQuery('''
      SELECT s.id
      FROM ledger_settlements s
      LEFT JOIN money_transactions reversal
        ON reversal.reference_code = 'ledger-reversal:' || s.id
      WHERE s.transaction_id = ? OR reversal.id = ?
      LIMIT 1
    ''', [transactionId, transactionId]);
    if (links.isNotEmpty) {
      throw StateError(
        'This transaction belongs to a ledger settlement. Edit or reverse it from Ledger.',
      );
    }
  }

  Future<void> create(MoneyTransactionRecord transaction) async {
    await createMany([transaction]);
  }

  /// Inserts a group of transactions atomically. If any row fails validation,
  /// uniqueness, foreign-key, or audit-event insertion, the database rolls
  /// back the entire batch. Importers should use this instead of repeated
  /// [create] calls when partial imports would be misleading.
  void _validateTransactionShape(MoneyTransactionRecord transaction) {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }
  }

  Future<void> createMany(
    List<MoneyTransactionRecord> transactions, {
    Map<String, Object?>? importSummary,
  }) async {
    ensureOwner();
    if (transactions.isEmpty) return;
    if (transactions.length > 5000) {
      throw ArgumentError('A transaction batch cannot exceed 5,000 rows.');
    }

    // Reject malformed transaction shapes before opening a database
    // transaction. Account/category existence and uniqueness remain checked
    // inside the transaction to avoid races between validation and insert.
    for (final transaction in transactions) {
      _validateTransactionShape(transaction);
    }

    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final createdAt = DateTime.now().toUtc();
      for (final transaction in transactions) {
        await _insertValidated(txn, transaction, createdAt);
      }
      if (importSummary != null) {
        final batchId = (importSummary['batch_id'] as String?)?.trim();
        if (batchId == null || batchId.isEmpty) {
          throw ArgumentError('Import batch ID is required.');
        }
        await txn.insert('audit_events', {
          'id': 'sms_import_$batchId',
          'entity_type': 'bank_sms_import_batch',
          'entity_id': batchId,
          'action': 'imported',
          'occurred_at': createdAt.toIso8601String(),
          'details_json': jsonEncode(importSummary),
        });
      }
    });
  }

  Future<void> _insertValidated(
    ProfileDatabaseHandle executor,
    MoneyTransactionRecord transaction,
    DateTime createdAt,
  ) async {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    final referenceCode = transaction.referenceCode?.trim();
    if (referenceCode != null && referenceCode.isNotEmpty) {
      final duplicateReference = await executor.rawQuery('''
        SELECT id FROM money_transactions
        WHERE is_deleted = 0 AND UPPER(TRIM(reference_code)) = UPPER(?)
        LIMIT 1
      ''', [referenceCode]);
      if (duplicateReference.isNotEmpty) {
        throw StateError(
            'A transaction with this bank reference already exists.');
      }
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }

    final existingRows = await executor.query(
      'money_transactions',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [transaction.id],
      limit: 1,
    );
    if (existingRows.isNotEmpty) {
      throw StateError('Transaction ID already exists.');
    }

    final sourceRows = await executor.query(
      'accounts',
      columns: ['id', 'currency_code', 'is_archived'],
      where: 'id = ?',
      whereArgs: [transaction.accountId],
      limit: 1,
    );
    if (sourceRows.isEmpty || sourceRows.first['is_archived'] == 1) {
      throw StateError('Source account does not exist or is archived.');
    }
    if (sourceRows.first['currency_code'] != transaction.currencyCode) {
      throw StateError(
          'Transaction currency must match the source account currency.');
    }

    if (transaction.kind == 'transfer') {
      final destinationRows = await executor.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.destinationAccountId],
        limit: 1,
      );
      if (destinationRows.isEmpty ||
          destinationRows.first['is_archived'] == 1) {
        throw StateError('Destination account does not exist or is archived.');
      }
      if (destinationRows.first['currency_code'] != transaction.currencyCode) {
        throw StateError('Transfer accounts must use the same currency.');
      }
    }

    if (transaction.categoryId != null) {
      final categories = await executor.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('Category does not exist or is archived.');
      }
      if (categories.first['kind'] != transaction.kind) {
        throw StateError('Category type does not match transaction type.');
      }
    }

    final createdAtIso = createdAt.toIso8601String();
    await executor.insert('money_transactions', transaction.toMap(createdAt));
    await executor.insert('audit_events', {
      'id': 'txn_${transaction.id}',
      'entity_type': 'transaction',
      'entity_id': transaction.id,
      'action': 'created',
      'occurred_at': createdAtIso,
      'details_json': null,
    });
  }

  Future<List<Map<String, Object?>>> list({
    String? kind,
    String? accountId,
    String? categoryId,
    String? fromUtc,
    String? toUtc,
    int limit = 500,
  }) async {
    ensureOwner();
    final clauses = <String>['is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null) {
      clauses.add('kind = ?');
      args.add(kind);
    }
    if (accountId != null) {
      clauses.add('(account_id = ? OR destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null) {
      clauses.add('category_id = ?');
      args.add(categoryId);
    }
    if (fromUtc != null) {
      clauses.add('occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('occurred_at < ?');
      args.add(toUtc);
    }
    return database.query(
      'money_transactions',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'occurred_at DESC, created_at DESC, id DESC',
      limit: limit.clamp(1, 5000),
    );
  }

  /// Loads one stable page of transaction history using a descending keyset cursor.
  /// The cursor is the final row from the previous page, avoiding OFFSET scans and
  /// preventing duplicates when older pages are appended.
  /// Searches and filters the complete transaction table before paging.
  /// Search spans transaction text, both account names, category, kind,
  /// currency, reference and counterparty fields.
  Future<List<Map<String, Object?>>> searchPage({
    String? kind,
    String? accountId,
    String? categoryId,
    String? currencyCode,
    String? fromUtc,
    String? toUtc,
    int? minAmountMinor,
    int? maxAmountMinor,
    String query = '',
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    final clauses = <String>['t.is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null && kind != 'all') {
      clauses.add('t.kind = ?');
      args.add(kind);
    }
    if (accountId != null && accountId != 'all') {
      clauses.add('(t.account_id = ? OR t.destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null && categoryId != 'all') {
      clauses.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (currencyCode != null && currencyCode != 'all') {
      if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
        throw ArgumentError.value(currencyCode, 'currencyCode',
            'Expected a three-letter uppercase currency code.');
      }
      clauses.add('t.currency_code = ?');
      args.add(currencyCode);
    }
    if ((minAmountMinor != null || maxAmountMinor != null) &&
        (currencyCode == null || currencyCode == 'all')) {
      throw ArgumentError('Amount bounds require one selected currency.');
    }
    if (fromUtc != null) {
      clauses.add('t.occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('t.occurred_at < ?');
      args.add(toUtc);
    }
    if (minAmountMinor != null) {
      clauses.add('t.amount_minor >= ?');
      args.add(minAmountMinor);
    }
    if (maxAmountMinor != null) {
      clauses.add('t.amount_minor <= ?');
      args.add(maxAmountMinor);
    }
    final term = query.trim();
    if (term.isNotEmpty) {
      final pattern = '%${term.toLowerCase()}%';
      clauses.add('''(
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ?
      )''');
      args.addAll(List<Object?>.filled(9, pattern));
    }
    if (hasCursor) {
      clauses.add('''(
        t.occurred_at < ? OR
        (t.occurred_at = ? AND t.created_at < ?) OR
        (t.occurred_at = ? AND t.created_at = ? AND t.id < ?)
      )''');
      args.addAll([
        beforeOccurredAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeId,
      ]);
    }
    args.add(limit);
    return database.rawQuery('''
      SELECT t.*
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE ${clauses.join(' AND ')}
      ORDER BY t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', args);
  }

  Future<List<Map<String, Object?>>> listPage({
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    if (!hasCursor) {
      return database.query(
        'money_transactions',
        where: 'is_deleted = 0',
        orderBy: 'occurred_at DESC, created_at DESC, id DESC',
        limit: limit,
      );
    }
    return database.rawQuery('''
      SELECT * FROM money_transactions
      WHERE is_deleted = 0 AND (
        occurred_at < ? OR
        (occurred_at = ? AND created_at < ?) OR
        (occurred_at = ? AND created_at = ? AND id < ?)
      )
      ORDER BY occurred_at DESC, created_at DESC, id DESC
      LIMIT ?
    ''', [
      beforeOccurredAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeId,
      limit,
    ]);
  }

  /// A transfer is one logical row with source and destination accounts,
  /// so reports must exclude it from income and expense totals.
  Future<Map<String, Map<String, int>>> cashFlowTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT currency_code,
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COUNT(CASE WHEN kind = 'income' THEN 1 END) AS income_count,
        COUNT(CASE WHEN kind = 'expense' THEN 1 END) AS expense_count
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
      GROUP BY currency_code
      ORDER BY currency_code
    ''', [fromUtc, toUtc]);
    return {
      for (final row in rows)
        row['currency_code'] as String: {
          'income_minor': (row['income_minor'] as num).toInt(),
          'expense_minor': (row['expense_minor'] as num).toInt(),
          'income_count': (row['income_count'] as num).toInt(),
          'expense_count': (row['expense_count'] as num).toInt(),
        },
    };
  }

  /// Account-level activity for a date range. Every amount remains in the
  /// account/transaction currency; callers must not combine currency groups.
  Future<List<Map<String, Object?>>> accountActivityTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.name AS account_name,
        a.currency_code AS currency_code,
        COALESCE(SUM(CASE
          WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor,
        COUNT(t.id) AS transaction_count
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id, a.name, a.currency_code
      ORDER BY a.currency_code, a.name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT t.currency_code,
        t.category_id,
        COALESCE(c.name, 'Uncategorised') AS category_name,
        SUM(t.amount_minor) AS expense_minor,
        COUNT(*) AS transaction_count
      FROM money_transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.is_deleted = 0
        AND t.kind = 'expense'
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
      GROUP BY t.currency_code, t.category_id, c.name
      ORDER BY t.currency_code, expense_minor DESC,
        category_name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<Map<String, int>> cashFlowTotals({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN kind = 'transfer' THEN amount_minor ELSE 0 END), 0) AS transfer_minor
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
    ''', [fromUtc, toUtc]);
    return {
      'income_minor': (rows.first['income_minor'] as num).toInt(),
      'expense_minor': (rows.first['expense_minor'] as num).toInt(),
      'transfer_minor': (rows.first['transfer_minor'] as num).toInt(),
    };
  }

  /// Updates all user-editable financial links while preserving transaction kind.
  /// Every account/category reference is revalidated inside the same transaction.
  Future<void> updateFinancialDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
    required String accountId,
    required String? destinationAccountId,
    required String? categoryId,
  }) async {
    ensureOwner();
    if (amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }

    await database.transaction((txn) async {
      final existingRows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final existing = existingRows.first;
      final kind = existing['kind'] as String;
      final currency = existing['currency_code'] as String;

      final sourceRows = await txn.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [accountId],
        limit: 1,
      );
      if (sourceRows.isEmpty ||
          sourceRows.first['is_archived'] == 1 ||
          sourceRows.first['currency_code'] != currency) {
        throw StateError(
            'Select an active source account with matching currency.');
      }

      if (kind == 'transfer') {
        if (destinationAccountId == null ||
            destinationAccountId == accountId ||
            categoryId != null) {
          throw ArgumentError(
              'Transfer requires two different accounts and no category.');
        }
        final destinationRows = await txn.query(
          'accounts',
          columns: ['id', 'currency_code', 'is_archived'],
          where: 'id = ?',
          whereArgs: [destinationAccountId],
          limit: 1,
        );
        if (destinationRows.isEmpty ||
            destinationRows.first['is_archived'] == 1 ||
            destinationRows.first['currency_code'] != currency) {
          throw StateError(
              'Select an active destination account with matching currency.');
        }
      } else {
        if (destinationAccountId != null) {
          throw ArgumentError(
              'Income and expense cannot have a destination account.');
        }
        if (categoryId != null) {
          final categoryRows = await txn.query(
            'categories',
            columns: ['kind', 'is_archived'],
            where: 'id = ?',
            whereArgs: [categoryId],
            limit: 1,
          );
          if (categoryRows.isEmpty ||
              categoryRows.first['is_archived'] == 1 ||
              categoryRows.first['kind'] != kind) {
            throw StateError(
                'Select an active category matching the transaction type.');
          }
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {
          'amount_minor': amountMinor,
          'occurred_at': occurredAt,
          'note': note,
          'account_id': accountId,
          'destination_account_id': destinationAccountId,
          'category_id': categoryId,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('audit_events', {
        'id':
            'txn_${id}_financial_edit_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'financial_details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Updates editable transaction fields without changing its account/category links.
  /// Balance effects are recalculated from the updated row, never cached.
  Future<void> updateDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
  }) async {
    ensureOwner();
    if (amountMinor <= 0)
      throw ArgumentError('Transaction amount must be positive.');
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['is_deleted'] == 1) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'amount_minor': amountMinor,
            'occurred_at': occurredAt,
            'note': note,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_edited_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  Future<List<Map<String, Object?>>> listDeleted({
    int limit = 5000,
    String query = '',
  }) async {
    ensureOwner();
    final term = query.trim().toLowerCase();
    final pattern = '%$term%';
    return database.rawQuery('''
      SELECT t.*,
        (
          SELECT MAX(a.occurred_at)
          FROM audit_events a
          WHERE a.entity_type = 'transaction'
            AND a.entity_id = t.id
            AND a.action = 'soft_deleted'
        ) AS deleted_at
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE t.is_deleted = 1 AND (
        ? = '' OR
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ?
      )
      ORDER BY COALESCE(deleted_at, t.updated_at) DESC,
        t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', [
      term,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      limit.clamp(1, 5000),
    ]);
  }

  Future<void> restore(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] != 1) {
        throw StateError('Transaction is not in Bin.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'is_deleted': 0,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_restored_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'restored',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Assigns one active category to a compatible group of transactions.
  /// The whole update is rolled back if any row is invalid or ledger-controlled.
  Future<int> updateCategoryMany({
    required List<String> ids,
    required String categoryId,
  }) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError(
          'A bulk category update cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final categories = await txn.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('The selected category is unavailable.');
      }
      final categoryKind = categories.first['kind'] as String;
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'kind', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty || rows.first['is_deleted'] == 1) {
          throw StateError('A selected transaction is no longer active.');
        }
        if (rows.first['kind'] != categoryKind || categoryKind == 'transfer') {
          throw StateError(
              'The category does not match every selected transaction.');
        }
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'category_id': categoryId, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_category_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'category_updated',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  /// Creates a copy of an active, non-ledger transaction. Bank reference codes
  /// are intentionally not copied because they identify the original payment.
  Future<void> duplicate({
    required String originalId,
    required String newId,
  }) async {
    ensureOwner();
    if (newId.trim().isEmpty)
      throw ArgumentError('New transaction ID is required.');
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [originalId],
        limit: 1,
      );
      if (rows.isEmpty)
        throw StateError('The original transaction is unavailable.');
      await _ensureNotLedgerSettlementLinked(txn, originalId);
      final row = rows.first;
      final copy = MoneyTransactionRecord(
        id: newId,
        kind: row['kind'] as String,
        amountMinor: (row['amount_minor'] as num).toInt(),
        currencyCode: row['currency_code'] as String,
        occurredAt: row['occurred_at'] as String,
        accountId: row['account_id'] as String,
        categoryId: row['category_id'] as String?,
        destinationAccountId: row['destination_account_id'] as String?,
        note: row['note'] as String?,
        counterpartyName: row['counterparty_name'] as String?,
        referenceCode: null,
      );
      await _insertValidated(txn, copy, DateTime.now().toUtc());
      await txn.insert('audit_events', {
        'id': 'txn_${newId}_duplicated',
        'entity_type': 'transaction',
        'entity_id': newId,
        'action': 'duplicated',
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
        'details_json': jsonEncode({'source_transaction_id': originalId}),
      });
    });
  }

  /// Moves a selected group of active transactions to Bin atomically.
  /// If any item is ledger-settlement-linked, the whole batch is rejected.
  Future<int> softDeleteMany(List<String> ids) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError('A bulk delete cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty)
          throw StateError('A selected transaction no longer exists.');
        if (rows.first['is_deleted'] == 1) continue;
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'is_deleted': 1, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'soft_deleted',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  Future<void> softDelete(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] == 1) return;
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {'is_deleted': 1, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      final auditId =
          'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}';
      await txn.insert('audit_events', {
        'id': auditId,
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'soft_deleted',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }
}

/// Profile-scoped bank-SMS import attempt history. Successful rows are
/// committed atomically with their transactions; failed rows contain only
/// aggregate counts and a generic failure code, never SMS or financial data.
final class BankSmsImportHistoryRepository extends _ProfileRepository {
  BankSmsImportHistoryRepository(super.profileId, super.database);

  Future<void> recordFailure({
    required String batchId,
    required int detectedCount,
    required int selectedCount,
    required int duplicateCount,
    required int invalidCount,
  }) async {
    ensureOwner();
    if (batchId.trim().isEmpty ||
        [detectedCount, selectedCount, duplicateCount, invalidCount]
            .any((value) => value < 0)) {
      throw ArgumentError('Invalid SMS import failure summary.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      await txn.insert('audit_events', {
        'id': 'sms_import_failed_$batchId',
        'entity_type': 'bank_sms_import_batch',
        'entity_id': batchId,
        'action': 'failed',
        'occurred_at': now,
        // Metadata-only by design. Do not add SMS bodies or financial fields.
        'details_json': jsonEncode({
          'detected_count': detectedCount,
          'selected_count': selectedCount,
          'duplicate_count': duplicateCount,
          'invalid_count': invalidCount,
          'failure_code': 'atomic_batch_save_failed',
        }),
      });
    });
  }

  Future<List<Map<String, Object?>>> list({int limit = 20}) async {
    ensureOwner();
    if (limit < 1 || limit > 100) {
      throw ArgumentError('History limit must be between 1 and 100.');
    }
    return database.query(
      'audit_events',
      columns: ['id', 'entity_id', 'action', 'occurred_at', 'details_json'],
      where: "entity_type = ? AND action IN (?, ?)",
      whereArgs: ['bank_sms_import_batch', 'imported', 'failed'],
      orderBy: 'occurred_at DESC, id DESC',
      limit: limit,
    );
  }
}
).hasMatch(account.currencyCode)) {
      throw ArgumentError.value(
        account.currencyCode,
        'currencyCode',
        'Currency code must be exactly three uppercase ASCII letters.',
      );
    }
    final last4 = _normalizeLast4(account.accountLast4);
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('accounts', {
      'id': id,
      'name': name,
      'account_type': account.type,
      'account_last4': last4,
      'currency_code': account.currencyCode,
      'opening_balance_minor': account.openingBalanceMinor,
      'created_at': now,
      'updated_at': now,
    });
  }

  String? _normalizeLast4(String? value) {
    final clean = value?.trim();
    if (clean == null || clean.isEmpty) return null;
    if (!RegExp(r'^\d{4}$').hasMatch(clean)) {
      throw ArgumentError(
          'Bank account suffix must contain exactly four digits.');
    }
    return clean;
  }

  Future<void> updateAccountLast4(String id, String? last4) async {
    ensureOwner();
    await database.update(
      'accounts',
      {
        'account_last4': _normalizeLast4(last4),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'accounts',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'name COLLATE NOCASE ASC',
    );
  }

  Future<AccountBalance> balance(String accountId) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.id = ?
      GROUP BY a.id
    ''', [accountId]);
    if (rows.isEmpty) throw StateError('Account not found in this profile.');
    final row = rows.first;
    int value(String key) => (row[key] as num).toInt();
    return AccountBalance(
      accountId: row['account_id'] as String,
      currencyCode: row['currency_code'] as String,
      openingBalanceMinor: value('opening_balance_minor'),
      incomeMinor: value('income_minor'),
      expenseMinor: value('expense_minor'),
      transferInMinor: value('transfer_in_minor'),
      transferOutMinor: value('transfer_out_minor'),
    );
  }

  Future<List<AccountBalance>> allBalances() async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.currency_code AS currency_code,
        a.opening_balance_minor AS opening_balance_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id
      ORDER BY a.name COLLATE NOCASE ASC
    ''');
    int value(Map<String, Object?> row, String key) =>
        (row[key] as num).toInt();
    return rows
        .map((row) => AccountBalance(
              accountId: row['account_id'] as String,
              currencyCode: row['currency_code'] as String,
              openingBalanceMinor: value(row, 'opening_balance_minor'),
              incomeMinor: value(row, 'income_minor'),
              expenseMinor: value(row, 'expense_minor'),
              transferInMinor: value(row, 'transfer_in_minor'),
              transferOutMinor: value(row, 'transfer_out_minor'),
            ))
        .toList();
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Account name is required.');
    await database.update(
      'accounts',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final accounts = await txn.query(
        'accounts',
        columns: ['id', 'is_archived'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (accounts.isEmpty || accounts.first['is_archived'] == 1) {
        throw StateError('Active account not found.');
      }
      final recurring = await txn.query(
        'recurring_rules',
        columns: ['id'],
        where:
            'is_active = 1 AND (account_id = ? OR destination_account_id = ?)',
        whereArgs: [id, id],
        limit: 1,
      );
      if (recurring.isNotEmpty) {
        throw StateError(
          'Pause or delete active recurring reminders using this account before archiving it.',
        );
      }
      await txn.update(
        'accounts',
        {
          'is_archived': 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ? AND is_archived = 0',
        whereArgs: [id],
      );
    });
  }
}

final class CategoryRepository extends _ProfileRepository {
  CategoryRepository(super.profileId, super.database);

  Future<void> create(CategoryRecord category) async {
    ensureOwner();
    final id = category.id.trim();
    final name = category.name.trim();
    if (id.isEmpty) throw ArgumentError('Category ID is required.');
    if (name.isEmpty) throw ArgumentError('Category name is required.');
    if (category.kind != 'income' && category.kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }

    if (category.parentId != null) {
      final parents = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived', 'parent_id'],
        where: 'id = ?',
        whereArgs: [category.parentId],
        limit: 1,
      );
      if (parents.isEmpty ||
          parents.first['is_archived'] == 1 ||
          parents.first['kind'] != category.kind ||
          parents.first['parent_id'] != null) {
        throw StateError(
            'Subcategory parent must be an active top-level category of the same type.');
      }
    }

    // Avoid duplicate active names within the same category tree. Compare
    // case-insensitively and trim input so UI and repository enforce one rule.
    final sameName = await database.query(
      'categories',
      columns: ['id', 'parent_id'],
      where: 'kind = ? AND is_archived = 0 AND name = ? COLLATE NOCASE',
      whereArgs: [category.kind, name],
    );
    if (sameName.any((row) => row['parent_id'] == category.parentId)) {
      throw StateError('An active category with this name already exists here.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('categories', {
      'id': id,
      'name': name,
      'kind': category.kind,
      'parent_id': category.parentId,
      'icon_code_point': category.iconCodePoint,
      'color_argb': category.colorArgb,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> listAll({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'categories',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'kind, parent_id, name COLLATE NOCASE',
    );
  }

  Future<void> rename(String id, String name) async {
    ensureOwner();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Category name is required.');
    await database.update(
      'categories',
      {'name': clean, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) async {
    ensureOwner();
    final children = await database.query(
      'categories',
      columns: ['id'],
      where: 'parent_id = ? AND is_archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (children.isNotEmpty) {
      throw StateError('Archive or move the subcategories first.');
    }
    final used = await database.query(
      'money_transactions',
      columns: ['id'],
      where: 'category_id = ? AND is_deleted = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (used.isNotEmpty) {
      throw StateError(
          'This category is used by transactions. Keep it for history instead of archiving it.');
    }
    final recurring = await database.query(
      'recurring_rules',
      columns: ['id'],
      where: 'category_id = ? AND is_active = 1',
      whereArgs: [id],
      limit: 1,
    );
    if (recurring.isNotEmpty) {
      throw StateError(
        'Pause or delete active recurring reminders using this category before archiving it.',
      );
    }
    await database.update(
      'categories',
      {
        'is_archived': 1,
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> list(String kind) {
    ensureOwner();
    if (kind != 'income' && kind != 'expense') {
      throw ArgumentError('Category kind must be income or expense.');
    }
    return database.query(
      'categories',
      where: 'kind = ? AND is_archived = 0',
      whereArgs: [kind],
      orderBy: 'parent_id, name COLLATE NOCASE',
    );
  }
}

final class BudgetRepository extends _ProfileRepository {
  BudgetRepository(super.profileId, super.database);

  Future<void> create({
    required String id,
    required String name,
    required String periodType,
    required String periodStart,
    required String periodEnd,
    required int amountMinor,
    String currencyCode = 'INR',
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(currencyCode, 'currencyCode',
          'Expected a three-letter uppercase currency code.');
    }
    if (!{'weekly', 'monthly', 'yearly'}.contains(periodType)) {
      throw ArgumentError('Unsupported budget period.');
    }
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (periodEnd.compareTo(periodStart) <= 0) {
      throw ArgumentError('Budget end must be after its start.');
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('budgets', {
      'id': id,
      'name': name.trim(),
      'period_type': periodType,
      'period_start': periodStart,
      'period_end': periodEnd,
      'amount_minor': amountMinor,
      'currency_code': currencyCode,
      'category_id': categoryId,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Map<String, Object?>>> list({bool includeArchived = false}) {
    ensureOwner();
    return database.query(
      'budgets',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'period_start DESC, name COLLATE NOCASE ASC',
    );
  }

  Future<int> spentMinor(Map<String, Object?> budget) async {
    ensureOwner();
    final categoryId = budget['category_id'] as String?;
    final rows = await database.rawQuery("""
      SELECT COALESCE(SUM(amount_minor), 0) AS spent_minor
      FROM money_transactions
      WHERE is_deleted = 0
        AND kind = 'expense'
        AND currency_code = ?
        AND occurred_at >= ?
        AND occurred_at < ?
        AND (? IS NULL OR category_id = ?)
    """, [
      (budget['currency_code'] as String?) ?? 'INR',
      budget['period_start'],
      budget['period_end'],
      categoryId,
      categoryId,
    ]);
    return (rows.first['spent_minor'] as num).toInt();
  }

  Future<void> updateDetails({
    required String id,
    required String name,
    required int amountMinor,
    String? currencyCode,
    String? categoryId,
  }) async {
    ensureOwner();
    if (name.trim().isEmpty) throw ArgumentError('Budget name is required.');
    if (amountMinor <= 0)
      throw ArgumentError('Budget amount must be positive.');
    if (currencyCode != null && !RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Expected a three-letter uppercase currency code.',
      );
    }
    if (categoryId != null) {
      final categories = await database.query(
        'categories',
        columns: ['id', 'kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty ||
          categories.first['kind'] != 'expense' ||
          categories.first['is_archived'] == 1) {
        throw StateError('Budget category must be an active expense category.');
      }
    }
    final values = <String, Object?>{
      'name': name.trim(),
      'amount_minor': amountMinor,
      'category_id': categoryId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (currencyCode != null) values['currency_code'] = currencyCode;
    final changed = await database.update(
      'budgets',
      values,
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw StateError('Budget was not found or is archived.');
    }
  }

  Future<void> setArchived(String id, bool archived) async {
    ensureOwner();
    await database.update(
      'budgets',
      {
        'is_archived': archived ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> archive(String id) => setArchived(id, true);
}

final class TransactionRepository extends _ProfileRepository {
  TransactionRepository(super.profileId, super.database);

  /// Ledger settlement finance rows are controlled by LedgerRepository.
  /// Generic transaction edits/deletes would otherwise desynchronize the
  /// settlement amount, account movement, or reversal lifecycle.
  Future<void> _ensureNotLedgerSettlementLinked(
    ProfileDatabaseHandle executor,
    String transactionId,
  ) async {
    final links = await executor.rawQuery('''
      SELECT s.id
      FROM ledger_settlements s
      LEFT JOIN money_transactions reversal
        ON reversal.reference_code = 'ledger-reversal:' || s.id
      WHERE s.transaction_id = ? OR reversal.id = ?
      LIMIT 1
    ''', [transactionId, transactionId]);
    if (links.isNotEmpty) {
      throw StateError(
        'This transaction belongs to a ledger settlement. Edit or reverse it from Ledger.',
      );
    }
  }

  Future<void> create(MoneyTransactionRecord transaction) async {
    await createMany([transaction]);
  }

  /// Inserts a group of transactions atomically. If any row fails validation,
  /// uniqueness, foreign-key, or audit-event insertion, the database rolls
  /// back the entire batch. Importers should use this instead of repeated
  /// [create] calls when partial imports would be misleading.
  void _validateTransactionShape(MoneyTransactionRecord transaction) {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }
  }

  Future<void> createMany(
    List<MoneyTransactionRecord> transactions, {
    Map<String, Object?>? importSummary,
  }) async {
    ensureOwner();
    if (transactions.isEmpty) return;
    if (transactions.length > 5000) {
      throw ArgumentError('A transaction batch cannot exceed 5,000 rows.');
    }

    // Reject malformed transaction shapes before opening a database
    // transaction. Account/category existence and uniqueness remain checked
    // inside the transaction to avoid races between validation and insert.
    for (final transaction in transactions) {
      _validateTransactionShape(transaction);
    }

    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final createdAt = DateTime.now().toUtc();
      for (final transaction in transactions) {
        await _insertValidated(txn, transaction, createdAt);
      }
      if (importSummary != null) {
        final batchId = (importSummary['batch_id'] as String?)?.trim();
        if (batchId == null || batchId.isEmpty) {
          throw ArgumentError('Import batch ID is required.');
        }
        await txn.insert('audit_events', {
          'id': 'sms_import_$batchId',
          'entity_type': 'bank_sms_import_batch',
          'entity_id': batchId,
          'action': 'imported',
          'occurred_at': createdAt.toIso8601String(),
          'details_json': jsonEncode(importSummary),
        });
      }
    });
  }

  Future<void> _insertValidated(
    ProfileDatabaseHandle executor,
    MoneyTransactionRecord transaction,
    DateTime createdAt,
  ) async {
    if (transaction.id.trim().isEmpty) {
      throw ArgumentError('Transaction ID is required.');
    }
    if (transaction.amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }
    final referenceCode = transaction.referenceCode?.trim();
    if (referenceCode != null && referenceCode.isNotEmpty) {
      final duplicateReference = await executor.rawQuery('''
        SELECT id FROM money_transactions
        WHERE is_deleted = 0 AND UPPER(TRIM(reference_code)) = UPPER(?)
        LIMIT 1
      ''', [referenceCode]);
      if (duplicateReference.isNotEmpty) {
        throw StateError(
            'A transaction with this bank reference already exists.');
      }
    }
    if (!{'income', 'expense', 'transfer'}.contains(transaction.kind)) {
      throw ArgumentError('Unsupported transaction kind.');
    }
    if (transaction.kind == 'transfer') {
      if (transaction.destinationAccountId == null ||
          transaction.destinationAccountId == transaction.accountId ||
          transaction.categoryId != null) {
        throw ArgumentError(
            'Transfer requires two different accounts and no category.');
      }
    } else if (transaction.destinationAccountId != null) {
      throw ArgumentError('Income/expense cannot have a destination account.');
    }

    final existingRows = await executor.query(
      'money_transactions',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [transaction.id],
      limit: 1,
    );
    if (existingRows.isNotEmpty) {
      throw StateError('Transaction ID already exists.');
    }

    final sourceRows = await executor.query(
      'accounts',
      columns: ['id', 'currency_code', 'is_archived'],
      where: 'id = ?',
      whereArgs: [transaction.accountId],
      limit: 1,
    );
    if (sourceRows.isEmpty || sourceRows.first['is_archived'] == 1) {
      throw StateError('Source account does not exist or is archived.');
    }
    if (sourceRows.first['currency_code'] != transaction.currencyCode) {
      throw StateError(
          'Transaction currency must match the source account currency.');
    }

    if (transaction.kind == 'transfer') {
      final destinationRows = await executor.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.destinationAccountId],
        limit: 1,
      );
      if (destinationRows.isEmpty ||
          destinationRows.first['is_archived'] == 1) {
        throw StateError('Destination account does not exist or is archived.');
      }
      if (destinationRows.first['currency_code'] != transaction.currencyCode) {
        throw StateError('Transfer accounts must use the same currency.');
      }
    }

    if (transaction.categoryId != null) {
      final categories = await executor.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [transaction.categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('Category does not exist or is archived.');
      }
      if (categories.first['kind'] != transaction.kind) {
        throw StateError('Category type does not match transaction type.');
      }
    }

    final createdAtIso = createdAt.toIso8601String();
    await executor.insert('money_transactions', transaction.toMap(createdAt));
    await executor.insert('audit_events', {
      'id': 'txn_${transaction.id}',
      'entity_type': 'transaction',
      'entity_id': transaction.id,
      'action': 'created',
      'occurred_at': createdAtIso,
      'details_json': null,
    });
  }

  Future<List<Map<String, Object?>>> list({
    String? kind,
    String? accountId,
    String? categoryId,
    String? fromUtc,
    String? toUtc,
    int limit = 500,
  }) async {
    ensureOwner();
    final clauses = <String>['is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null) {
      clauses.add('kind = ?');
      args.add(kind);
    }
    if (accountId != null) {
      clauses.add('(account_id = ? OR destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null) {
      clauses.add('category_id = ?');
      args.add(categoryId);
    }
    if (fromUtc != null) {
      clauses.add('occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('occurred_at < ?');
      args.add(toUtc);
    }
    return database.query(
      'money_transactions',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'occurred_at DESC, created_at DESC, id DESC',
      limit: limit.clamp(1, 5000),
    );
  }

  /// Loads one stable page of transaction history using a descending keyset cursor.
  /// The cursor is the final row from the previous page, avoiding OFFSET scans and
  /// preventing duplicates when older pages are appended.
  /// Searches and filters the complete transaction table before paging.
  /// Search spans transaction text, both account names, category, kind,
  /// currency, reference and counterparty fields.
  Future<List<Map<String, Object?>>> searchPage({
    String? kind,
    String? accountId,
    String? categoryId,
    String? currencyCode,
    String? fromUtc,
    String? toUtc,
    int? minAmountMinor,
    int? maxAmountMinor,
    String query = '',
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    final clauses = <String>['t.is_deleted = 0'];
    final args = <Object?>[];
    if (kind != null && kind != 'all') {
      clauses.add('t.kind = ?');
      args.add(kind);
    }
    if (accountId != null && accountId != 'all') {
      clauses.add('(t.account_id = ? OR t.destination_account_id = ?)');
      args
        ..add(accountId)
        ..add(accountId);
    }
    if (categoryId != null && categoryId != 'all') {
      clauses.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (currencyCode != null && currencyCode != 'all') {
      if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
        throw ArgumentError.value(currencyCode, 'currencyCode',
            'Expected a three-letter uppercase currency code.');
      }
      clauses.add('t.currency_code = ?');
      args.add(currencyCode);
    }
    if ((minAmountMinor != null || maxAmountMinor != null) &&
        (currencyCode == null || currencyCode == 'all')) {
      throw ArgumentError('Amount bounds require one selected currency.');
    }
    if (fromUtc != null) {
      clauses.add('t.occurred_at >= ?');
      args.add(fromUtc);
    }
    if (toUtc != null) {
      clauses.add('t.occurred_at < ?');
      args.add(toUtc);
    }
    if (minAmountMinor != null) {
      clauses.add('t.amount_minor >= ?');
      args.add(minAmountMinor);
    }
    if (maxAmountMinor != null) {
      clauses.add('t.amount_minor <= ?');
      args.add(maxAmountMinor);
    }
    final term = query.trim();
    if (term.isNotEmpty) {
      final pattern = '%${term.toLowerCase()}%';
      clauses.add('''(
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ?
      )''');
      args.addAll(List<Object?>.filled(9, pattern));
    }
    if (hasCursor) {
      clauses.add('''(
        t.occurred_at < ? OR
        (t.occurred_at = ? AND t.created_at < ?) OR
        (t.occurred_at = ? AND t.created_at = ? AND t.id < ?)
      )''');
      args.addAll([
        beforeOccurredAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeOccurredAt,
        beforeCreatedAt,
        beforeId,
      ]);
    }
    args.add(limit);
    return database.rawQuery('''
      SELECT t.*
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE ${clauses.join(' AND ')}
      ORDER BY t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', args);
  }

  Future<List<Map<String, Object?>>> listPage({
    String? beforeOccurredAt,
    String? beforeCreatedAt,
    String? beforeId,
    int pageSize = 200,
  }) async {
    ensureOwner();
    final limit = pageSize.clamp(1, 500);
    final hasCursor =
        beforeOccurredAt != null && beforeCreatedAt != null && beforeId != null;
    if (!hasCursor &&
        (beforeOccurredAt != null ||
            beforeCreatedAt != null ||
            beforeId != null)) {
      throw ArgumentError('A complete transaction page cursor is required.');
    }
    if (!hasCursor) {
      return database.query(
        'money_transactions',
        where: 'is_deleted = 0',
        orderBy: 'occurred_at DESC, created_at DESC, id DESC',
        limit: limit,
      );
    }
    return database.rawQuery('''
      SELECT * FROM money_transactions
      WHERE is_deleted = 0 AND (
        occurred_at < ? OR
        (occurred_at = ? AND created_at < ?) OR
        (occurred_at = ? AND created_at = ? AND id < ?)
      )
      ORDER BY occurred_at DESC, created_at DESC, id DESC
      LIMIT ?
    ''', [
      beforeOccurredAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeOccurredAt,
      beforeCreatedAt,
      beforeId,
      limit,
    ]);
  }

  /// A transfer is one logical row with source and destination accounts,
  /// so reports must exclude it from income and expense totals.
  Future<Map<String, Map<String, int>>> cashFlowTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT currency_code,
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COUNT(CASE WHEN kind = 'income' THEN 1 END) AS income_count,
        COUNT(CASE WHEN kind = 'expense' THEN 1 END) AS expense_count
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
      GROUP BY currency_code
      ORDER BY currency_code
    ''', [fromUtc, toUtc]);
    return {
      for (final row in rows)
        row['currency_code'] as String: {
          'income_minor': (row['income_minor'] as num).toInt(),
          'expense_minor': (row['expense_minor'] as num).toInt(),
          'income_count': (row['income_count'] as num).toInt(),
          'expense_count': (row['expense_count'] as num).toInt(),
        },
    };
  }

  /// Account-level activity for a date range. Every amount remains in the
  /// account/transaction currency; callers must not combine currency groups.
  Future<List<Map<String, Object?>>> accountActivityTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT
        a.id AS account_id,
        a.name AS account_name,
        a.currency_code AS currency_code,
        COALESCE(SUM(CASE
          WHEN t.kind = 'income' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'expense' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.destination_account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_in_minor,
        COALESCE(SUM(CASE
          WHEN t.kind = 'transfer' AND t.account_id = a.id
          THEN t.amount_minor ELSE 0 END), 0) AS transfer_out_minor,
        COUNT(t.id) AS transaction_count
      FROM accounts a
      LEFT JOIN money_transactions t
        ON t.is_deleted = 0
        AND t.currency_code = a.currency_code
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
        AND (t.account_id = a.id OR t.destination_account_id = a.id)
      WHERE a.is_archived = 0
      GROUP BY a.id, a.name, a.currency_code
      ORDER BY a.currency_code, a.name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<List<Map<String, Object?>>> expenseCategoryTotalsByCurrency({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    return database.rawQuery('''
      SELECT t.currency_code,
        t.category_id,
        COALESCE(c.name, 'Uncategorised') AS category_name,
        SUM(t.amount_minor) AS expense_minor,
        COUNT(*) AS transaction_count
      FROM money_transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.is_deleted = 0
        AND t.kind = 'expense'
        AND t.occurred_at >= ?
        AND t.occurred_at < ?
      GROUP BY t.currency_code, t.category_id, c.name
      ORDER BY t.currency_code, expense_minor DESC,
        category_name COLLATE NOCASE
    ''', [fromUtc, toUtc]);
  }

  Future<Map<String, int>> cashFlowTotals({
    required String fromUtc,
    required String toUtc,
  }) async {
    ensureOwner();
    final rows = await database.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN kind = 'income' THEN amount_minor ELSE 0 END), 0) AS income_minor,
        COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount_minor ELSE 0 END), 0) AS expense_minor,
        COALESCE(SUM(CASE WHEN kind = 'transfer' THEN amount_minor ELSE 0 END), 0) AS transfer_minor
      FROM money_transactions
      WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
    ''', [fromUtc, toUtc]);
    return {
      'income_minor': (rows.first['income_minor'] as num).toInt(),
      'expense_minor': (rows.first['expense_minor'] as num).toInt(),
      'transfer_minor': (rows.first['transfer_minor'] as num).toInt(),
    };
  }

  /// Updates all user-editable financial links while preserving transaction kind.
  /// Every account/category reference is revalidated inside the same transaction.
  Future<void> updateFinancialDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
    required String accountId,
    required String? destinationAccountId,
    required String? categoryId,
  }) async {
    ensureOwner();
    if (amountMinor <= 0) {
      throw ArgumentError('Transaction amount must be positive.');
    }

    await database.transaction((txn) async {
      final existingRows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final existing = existingRows.first;
      final kind = existing['kind'] as String;
      final currency = existing['currency_code'] as String;

      final sourceRows = await txn.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [accountId],
        limit: 1,
      );
      if (sourceRows.isEmpty ||
          sourceRows.first['is_archived'] == 1 ||
          sourceRows.first['currency_code'] != currency) {
        throw StateError(
            'Select an active source account with matching currency.');
      }

      if (kind == 'transfer') {
        if (destinationAccountId == null ||
            destinationAccountId == accountId ||
            categoryId != null) {
          throw ArgumentError(
              'Transfer requires two different accounts and no category.');
        }
        final destinationRows = await txn.query(
          'accounts',
          columns: ['id', 'currency_code', 'is_archived'],
          where: 'id = ?',
          whereArgs: [destinationAccountId],
          limit: 1,
        );
        if (destinationRows.isEmpty ||
            destinationRows.first['is_archived'] == 1 ||
            destinationRows.first['currency_code'] != currency) {
          throw StateError(
              'Select an active destination account with matching currency.');
        }
      } else {
        if (destinationAccountId != null) {
          throw ArgumentError(
              'Income and expense cannot have a destination account.');
        }
        if (categoryId != null) {
          final categoryRows = await txn.query(
            'categories',
            columns: ['kind', 'is_archived'],
            where: 'id = ?',
            whereArgs: [categoryId],
            limit: 1,
          );
          if (categoryRows.isEmpty ||
              categoryRows.first['is_archived'] == 1 ||
              categoryRows.first['kind'] != kind) {
            throw StateError(
                'Select an active category matching the transaction type.');
          }
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {
          'amount_minor': amountMinor,
          'occurred_at': occurredAt,
          'note': note,
          'account_id': accountId,
          'destination_account_id': destinationAccountId,
          'category_id': categoryId,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('audit_events', {
        'id':
            'txn_${id}_financial_edit_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'financial_details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Updates editable transaction fields without changing its account/category links.
  /// Balance effects are recalculated from the updated row, never cached.
  Future<void> updateDetails({
    required String id,
    required int amountMinor,
    required String occurredAt,
    required String? note,
  }) async {
    ensureOwner();
    if (amountMinor <= 0)
      throw ArgumentError('Transaction amount must be positive.');
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['is_deleted'] == 1) {
        throw StateError('Active transaction not found.');
      }
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'amount_minor': amountMinor,
            'occurred_at': occurredAt,
            'note': note,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_edited_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'details_updated',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  Future<List<Map<String, Object?>>> listDeleted({
    int limit = 5000,
    String query = '',
  }) async {
    ensureOwner();
    final term = query.trim().toLowerCase();
    final pattern = '%$term%';
    return database.rawQuery('''
      SELECT t.*,
        (
          SELECT MAX(a.occurred_at)
          FROM audit_events a
          WHERE a.entity_type = 'transaction'
            AND a.entity_id = t.id
            AND a.action = 'soft_deleted'
        ) AS deleted_at
      FROM money_transactions t
      LEFT JOIN accounts src ON src.id = t.account_id
      LEFT JOIN accounts dst ON dst.id = t.destination_account_id
      LEFT JOIN categories cat ON cat.id = t.category_id
      WHERE t.is_deleted = 1 AND (
        ? = '' OR
        LOWER(COALESCE(t.note, '')) LIKE ? OR
        LOWER(t.kind) LIKE ? OR
        CAST(t.amount_minor AS TEXT) LIKE ? OR
        LOWER(t.currency_code) LIKE ? OR
        LOWER(COALESCE(src.name, '')) LIKE ? OR
        LOWER(COALESCE(dst.name, '')) LIKE ? OR
        LOWER(COALESCE(cat.name, '')) LIKE ? OR
        LOWER(COALESCE(t.counterparty_name, '')) LIKE ? OR
        LOWER(COALESCE(t.reference_code, '')) LIKE ?
      )
      ORDER BY COALESCE(deleted_at, t.updated_at) DESC,
        t.occurred_at DESC, t.created_at DESC, t.id DESC
      LIMIT ?
    ''', [
      term,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      pattern,
      limit.clamp(1, 5000),
    ]);
  }

  Future<void> restore(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] != 1) {
        throw StateError('Transaction is not in Bin.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
          'money_transactions',
          {
            'is_deleted': 0,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id]);
      await txn.insert('audit_events', {
        'id': 'txn_${id}_restored_${DateTime.now().microsecondsSinceEpoch}',
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'restored',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }

  /// Assigns one active category to a compatible group of transactions.
  /// The whole update is rolled back if any row is invalid or ledger-controlled.
  Future<int> updateCategoryMany({
    required List<String> ids,
    required String categoryId,
  }) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError(
          'A bulk category update cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final categories = await txn.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categories.isEmpty || categories.first['is_archived'] == 1) {
        throw StateError('The selected category is unavailable.');
      }
      final categoryKind = categories.first['kind'] as String;
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'kind', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty || rows.first['is_deleted'] == 1) {
          throw StateError('A selected transaction is no longer active.');
        }
        if (rows.first['kind'] != categoryKind || categoryKind == 'transfer') {
          throw StateError(
              'The category does not match every selected transaction.');
        }
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'category_id': categoryId, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_category_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'category_updated',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  /// Creates a copy of an active, non-ledger transaction. Bank reference codes
  /// are intentionally not copied because they identify the original payment.
  Future<void> duplicate({
    required String originalId,
    required String newId,
  }) async {
    ensureOwner();
    if (newId.trim().isEmpty)
      throw ArgumentError('New transaction ID is required.');
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final rows = await txn.query(
        'money_transactions',
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [originalId],
        limit: 1,
      );
      if (rows.isEmpty)
        throw StateError('The original transaction is unavailable.');
      await _ensureNotLedgerSettlementLinked(txn, originalId);
      final row = rows.first;
      final copy = MoneyTransactionRecord(
        id: newId,
        kind: row['kind'] as String,
        amountMinor: (row['amount_minor'] as num).toInt(),
        currencyCode: row['currency_code'] as String,
        occurredAt: row['occurred_at'] as String,
        accountId: row['account_id'] as String,
        categoryId: row['category_id'] as String?,
        destinationAccountId: row['destination_account_id'] as String?,
        note: row['note'] as String?,
        counterpartyName: row['counterparty_name'] as String?,
        referenceCode: null,
      );
      await _insertValidated(txn, copy, DateTime.now().toUtc());
      await txn.insert('audit_events', {
        'id': 'txn_${newId}_duplicated',
        'entity_type': 'transaction',
        'entity_id': newId,
        'action': 'duplicated',
        'occurred_at': DateTime.now().toUtc().toIso8601String(),
        'details_json': jsonEncode({'source_transaction_id': originalId}),
      });
    });
  }

  /// Moves a selected group of active transactions to Bin atomically.
  /// If any item is ledger-settlement-linked, the whole batch is rejected.
  Future<int> softDeleteMany(List<String> ids) async {
    ensureOwner();
    final uniqueIds =
        ids.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
    if (uniqueIds.isEmpty) return 0;
    if (uniqueIds.length > 500) {
      throw ArgumentError('A bulk delete cannot exceed 500 transactions.');
    }
    return database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      final now = DateTime.now().toUtc().toIso8601String();
      var changed = 0;
      for (final id in uniqueIds) {
        final rows = await txn.query(
          'money_transactions',
          columns: ['id', 'is_deleted'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty)
          throw StateError('A selected transaction no longer exists.');
        if (rows.first['is_deleted'] == 1) continue;
        await _ensureNotLedgerSettlementLinked(txn, id);
        await txn.update(
          'money_transactions',
          {'is_deleted': 1, 'updated_at': now},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id],
        );
        await txn.insert('audit_events', {
          'id': 'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}',
          'entity_type': 'transaction',
          'entity_id': id,
          'action': 'soft_deleted',
          'occurred_at': now,
          'details_json': jsonEncode({'source': 'bulk_history_action'}),
        });
        changed++;
      }
      return changed;
    });
  }

  Future<void> softDelete(String id) async {
    ensureOwner();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'money_transactions',
        columns: ['id', 'is_deleted'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Transaction not found.');
      if (rows.first['is_deleted'] == 1) return;
      await _ensureNotLedgerSettlementLinked(txn, id);
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'money_transactions',
        {'is_deleted': 1, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      final auditId =
          'txn_${id}_deleted_${DateTime.now().microsecondsSinceEpoch}';
      await txn.insert('audit_events', {
        'id': auditId,
        'entity_type': 'transaction',
        'entity_id': id,
        'action': 'soft_deleted',
        'occurred_at': now,
        'details_json': null,
      });
    });
  }
}

/// Profile-scoped bank-SMS import attempt history. Successful rows are
/// committed atomically with their transactions; failed rows contain only
/// aggregate counts and a generic failure code, never SMS or financial data.
final class BankSmsImportHistoryRepository extends _ProfileRepository {
  BankSmsImportHistoryRepository(super.profileId, super.database);

  Future<void> recordFailure({
    required String batchId,
    required int detectedCount,
    required int selectedCount,
    required int duplicateCount,
    required int invalidCount,
  }) async {
    ensureOwner();
    if (batchId.trim().isEmpty ||
        [detectedCount, selectedCount, duplicateCount, invalidCount]
            .any((value) => value < 0)) {
      throw ArgumentError('Invalid SMS import failure summary.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.transaction((txn) async {
      assertProfileOwnership(requested: profileId, handle: txn);
      await txn.insert('audit_events', {
        'id': 'sms_import_failed_$batchId',
        'entity_type': 'bank_sms_import_batch',
        'entity_id': batchId,
        'action': 'failed',
        'occurred_at': now,
        // Metadata-only by design. Do not add SMS bodies or financial fields.
        'details_json': jsonEncode({
          'detected_count': detectedCount,
          'selected_count': selectedCount,
          'duplicate_count': duplicateCount,
          'invalid_count': invalidCount,
          'failure_code': 'atomic_batch_save_failed',
        }),
      });
    });
  }

  Future<List<Map<String, Object?>>> list({int limit = 20}) async {
    ensureOwner();
    if (limit < 1 || limit > 100) {
      throw ArgumentError('History limit must be between 1 and 100.');
    }
    return database.query(
      'audit_events',
      columns: ['id', 'entity_id', 'action', 'occurred_at', 'details_json'],
      where: "entity_type = ? AND action IN (?, ?)",
      whereArgs: ['bank_sms_import_batch', 'imported', 'failed'],
      orderBy: 'occurred_at DESC, id DESC',
      limit: limit,
    );
  }
}
