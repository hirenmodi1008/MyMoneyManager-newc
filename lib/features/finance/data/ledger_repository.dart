import '../../../core/database/profile_database.dart';
import '../../../core/profiles/profile_id.dart';

class LedgerRepository {
  LedgerRepository(this.profileId, this.database);
  final ProfileId profileId;
  final ProfileDatabaseHandle database;

  void _check() =>
      assertProfileOwnership(requested: profileId, handle: database);

  Future<void> createParty(
      {required String id,
      required String name,
      required String type,
      String? phone,
      String? note}) async {
    _check();
    final clean = name.trim();
    if (clean.isEmpty || !{'person', 'company'}.contains(type))
      throw ArgumentError('Valid party name and type are required.');
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('ledger_parties', {
      'id': id,
      'name': clean,
      'party_type': type,
      'phone': phone?.trim(),
      'note': note?.trim(),
      'created_at': now,
      'updated_at': now
    });
  }

  Future<List<Map<String, Object?>>> listParties() {
    _check();
    return database.query('ledger_parties',
        where: 'is_archived = 0', orderBy: 'name COLLATE NOCASE');
  }

  Future<List<Map<String, Object?>>> listArchivedParties() {
    _check();
    return database.query(
      'ledger_parties',
      where: 'is_archived = 1',
      orderBy: 'name COLLATE NOCASE',
    );
  }

  Future<void> updateParty({
    required String id,
    required String name,
    required String type,
    String? phone,
    String? note,
  }) async {
    _check();
    final clean = name.trim();
    if (clean.isEmpty || !{'person', 'company'}.contains(type)) {
      throw ArgumentError('Valid party name and type are required.');
    }
    final rows = await database.query(
      'ledger_parties',
      columns: ['id'],
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Active party not found.');
    await database.update(
      'ledger_parties',
      {
        'name': clean,
        'party_type': type,
        'phone': phone?.trim(),
        'note': note?.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
  }

  Future<void> archiveParty(String partyId) async {
    _check();
    await database.transaction((txn) async {
      final parties = await txn.query(
        'ledger_parties',
        columns: ['id'],
        where: 'id = ? AND is_archived = 0',
        whereArgs: [partyId],
        limit: 1,
      );
      if (parties.isEmpty) throw StateError('Active party not found.');
      final totals = await txn.rawQuery('''
        SELECT COALESCE(SUM(amount_minor - settled_minor), 0)
          AS outstanding_minor
        FROM ledger_entries
        WHERE party_id = ?
      ''', [partyId]);
      final outstanding = (totals.first['outstanding_minor'] as num).toInt();
      if (outstanding > 0) {
        throw StateError(
          'Settle all outstanding entries before archiving this party.',
        );
      }
      await txn.update(
        'ledger_parties',
        {
          'is_archived': 1,
          'updated_at': DateTime.now().toUtc().toIso8601String()
        },
        where: 'id = ? AND is_archived = 0',
        whereArgs: [partyId],
      );
    });
  }

  Future<void> restoreParty(String partyId) async {
    _check();
    final rows = await database.query(
      'ledger_parties',
      columns: ['id'],
      where: 'id = ? AND is_archived = 1',
      whereArgs: [partyId],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Archived party not found.');
    await database.update(
      'ledger_parties',
      {
        'is_archived': 0,
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      where: 'id = ? AND is_archived = 1',
      whereArgs: [partyId],
    );
  }

  Future<void> addEntry(
      {required String id,
      required String partyId,
      required String direction,
      required int amountMinor,
      required String currencyCode,
      required DateTime entryDate,
      DateTime? dueDate,
      String? note}) async {
    _check();
    if (!{'receivable', 'payable'}.contains(direction) ||
        amountMinor <= 0 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError('Invalid ledger entry or currency code.');
    }
    final parties = await database.query('ledger_parties',
        where: 'id = ? AND is_archived = 0', whereArgs: [partyId], limit: 1);
    if (parties.isEmpty)
      throw StateError('Party is not active in this profile.');
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('ledger_entries', {
      'id': id,
      'party_id': partyId,
      'direction': direction,
      'amount_minor': amountMinor,
      'settled_minor': 0,
      'currency_code': currencyCode,
      'entry_date': entryDate.toUtc().toIso8601String(),
      'due_date': dueDate?.toUtc().toIso8601String(),
      'note': note?.trim(),
      'created_at': now,
      'updated_at': now
    });
  }

  Future<void> settle({
    required String entryId,
    required int amountMinor,
    required String accountId,
    String? settlementId,
    String? transactionId,
    DateTime? occurredAt,
    String? note,
  }) async {
    _check();
    if (amountMinor <= 0) throw ArgumentError('Settlement must be positive.');
    final now = DateTime.now().toUtc();
    final eventAt = (occurredAt ?? now).toUtc();
    await database.transaction((txn) async {
      final rows = await txn.query(
        'ledger_entries',
        where: 'id = ?',
        whereArgs: [entryId],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Ledger entry not found.');
      final row = rows.first;
      final amount = (row['amount_minor'] as num).toInt();
      final settled = (row['settled_minor'] as num).toInt();
      if (amountMinor > amount - settled) {
        throw StateError('Settlement exceeds the outstanding amount.');
      }
      final currencyCode = row['currency_code'] as String;
      final accounts = await txn.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [accountId],
        limit: 1,
      );
      if (accounts.isEmpty || accounts.first['is_archived'] == 1) {
        throw StateError('Select an active account for this settlement.');
      }
      if (accounts.first['currency_code'] != currencyCode) {
        throw StateError(
            'Settlement account currency must match the ledger entry.');
      }
      final partyRows = await txn.query(
        'ledger_parties',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [row['party_id']],
        limit: 1,
      );
      if (partyRows.isEmpty) throw StateError('Ledger party not found.');
      final settlementKey = settlementId ?? ProfileId.generate().value;
      final financeTransactionId = transactionId ?? ProfileId.generate().value;
      final kind = row['direction'] == 'receivable' ? 'income' : 'expense';
      await txn.insert('money_transactions', {
        'id': financeTransactionId,
        'kind': kind,
        'amount_minor': amountMinor,
        'currency_code': currencyCode,
        'occurred_at': eventAt.toIso8601String(),
        'note': note?.trim().isNotEmpty == true
            ? note!.trim()
            : 'Ledger settlement: ${partyRows.first['name']}',
        'category_id': null,
        'account_id': accountId,
        'destination_account_id': null,
        'counterparty_name': partyRows.first['name'],
        'reference_code': 'ledger:$settlementKey',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      await txn.insert('audit_events', {
        'id': 'txn_$financeTransactionId',
        'entity_type': 'transaction',
        'entity_id': financeTransactionId,
        'action': 'created',
        'occurred_at': now.toIso8601String(),
        'details_json': null,
      });
      await txn.insert('ledger_settlements', {
        'id': settlementKey,
        'entry_id': entryId,
        'amount_minor': amountMinor,
        'occurred_at': eventAt.toIso8601String(),
        'note': note?.trim(),
        'account_id': accountId,
        'transaction_id': financeTransactionId,
        'created_at': now.toIso8601String(),
      });
      await txn.update(
        'ledger_entries',
        {
          'settled_minor': settled + amountMinor,
          'updated_at': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [entryId],
      );
    });
  }

  Future<void> editSettlement({
    required String settlementId,
    required int amountMinor,
    required String accountId,
    required DateTime occurredAt,
    String? note,
  }) async {
    _check();
    if (amountMinor <= 0) throw ArgumentError('Settlement must be positive.');
    final now = DateTime.now().toUtc();
    await database.transaction((txn) async {
      final rows = await txn.rawQuery('''
        SELECT s.*, e.amount_minor AS entry_amount_minor,
               e.settled_minor AS entry_settled_minor,
               e.currency_code, e.direction, e.party_id,
               p.name AS party_name
        FROM ledger_settlements s
        JOIN ledger_entries e ON e.id = s.entry_id
        JOIN ledger_parties p ON p.id = e.party_id
        WHERE s.id = ? AND s.is_reversed = 0
        LIMIT 1
      ''', [settlementId]);
      if (rows.isEmpty) throw StateError('Active settlement not found.');
      final row = rows.first;
      final previous = (row['amount_minor'] as num).toInt();
      final total = (row['entry_amount_minor'] as num).toInt();
      final settled = (row['entry_settled_minor'] as num).toInt();
      if (settled - previous + amountMinor > total) {
        throw StateError('Edited settlement exceeds the outstanding amount.');
      }
      final currency = row['currency_code'] as String;
      final accounts = await txn.query('accounts',
          columns: ['id', 'currency_code', 'is_archived'],
          where: 'id = ?',
          whereArgs: [accountId],
          limit: 1);
      if (accounts.isEmpty ||
          accounts.first['is_archived'] == 1 ||
          accounts.first['currency_code'] != currency) {
        throw StateError('Select an active account with matching currency.');
      }
      final transactionId = row['transaction_id'] as String?;
      if (transactionId == null) {
        throw StateError(
            'Linked finance transaction is missing; edit is blocked.');
      }
      final transactionRows = await txn.query('money_transactions',
          where: 'id = ?', whereArgs: [transactionId], limit: 1);
      if (transactionRows.isEmpty) {
        throw StateError(
            'Linked finance transaction is missing; edit is blocked.');
      }
      final linkedTransaction = transactionRows.first;
      final competingLinks = await txn.query(
        'ledger_settlements',
        columns: ['id'],
        where: 'transaction_id = ? AND id <> ?',
        whereArgs: [transactionId, settlementId],
        limit: 1,
      );
      if (competingLinks.isNotEmpty) {
        throw StateError(
          'Linked finance transaction is referenced by another settlement; edit is blocked.',
        );
      }
      final expectedKind =
          row['direction'] == 'receivable' ? 'income' : 'expense';
      if (linkedTransaction['is_deleted'] == 1 ||
          linkedTransaction['kind'] != expectedKind ||
          (linkedTransaction['amount_minor'] as num).toInt() != previous ||
          linkedTransaction['account_id'] != row['account_id'] ||
          linkedTransaction['currency_code'] != currency) {
        throw StateError(
          'Linked finance transaction does not match this settlement; edit is blocked.',
        );
      }
      await txn.update(
          'money_transactions',
          {
            'amount_minor': amountMinor,
            'account_id': accountId,
            'occurred_at': occurredAt.toUtc().toIso8601String(),
            'note': note?.trim().isNotEmpty == true
                ? note!.trim()
                : 'Ledger settlement: ${row['party_name']}',
            'updated_at': now.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [transactionId]);
      await txn.update(
          'ledger_settlements',
          {
            'amount_minor': amountMinor,
            'account_id': accountId,
            'occurred_at': occurredAt.toUtc().toIso8601String(),
            'note': note?.trim(),
          },
          where: 'id = ?',
          whereArgs: [settlementId]);
      await txn.update(
          'ledger_entries',
          {
            'settled_minor': settled - previous + amountMinor,
            'updated_at': now.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [row['entry_id']]);
      await txn.insert('audit_events', {
        'id': 'settlement_edit_${ProfileId.generate().value}',
        'entity_type': 'ledger_settlement',
        'entity_id': settlementId,
        'action': 'edited',
        'occurred_at': now.toIso8601String(),
        'details_json': null,
      });
    });
  }

  Future<void> reverseSettlement({
    required String settlementId,
    String? reason,
  }) async {
    _check();
    final now = DateTime.now().toUtc();
    await database.transaction((txn) async {
      final rows = await txn.rawQuery('''
        SELECT s.*, e.settled_minor, e.direction, e.currency_code,
               e.id AS ledger_entry_id, p.name AS party_name
        FROM ledger_settlements s
        JOIN ledger_entries e ON e.id = s.entry_id
        JOIN ledger_parties p ON p.id = e.party_id
        WHERE s.id = ? AND s.is_reversed = 0
        LIMIT 1
      ''', [settlementId]);
      if (rows.isEmpty) throw StateError('Active settlement not found.');
      final row = rows.first;
      final amount = (row['amount_minor'] as num).toInt();
      final settled = (row['settled_minor'] as num).toInt();
      if (amount > settled)
        throw StateError('Ledger settlement balance is inconsistent.');
      final originalId = row['transaction_id'] as String?;
      if (originalId == null) {
        throw StateError(
            'Linked finance transaction is missing; reversal is blocked.');
      }
      final original = await txn.query('money_transactions',
          where: 'id = ?', whereArgs: [originalId], limit: 1);
      if (original.isEmpty) {
        throw StateError(
            'Linked finance transaction is missing; reversal is blocked.');
      }
      final originalTxn = original.first;
      final competingLinks = await txn.query(
        'ledger_settlements',
        columns: ['id'],
        where: 'transaction_id = ? AND id <> ?',
        whereArgs: [originalId, settlementId],
        limit: 1,
      );
      if (competingLinks.isNotEmpty) {
        throw StateError(
          'Linked finance transaction is referenced by another settlement; reversal is blocked.',
        );
      }
      final expectedKind =
          row['direction'] == 'receivable' ? 'income' : 'expense';
      // A deleted original no longer contributes to account balances. Creating
      // an active opposite transaction here would therefore create a false
      // balance movement, so require the linked settlement transaction to be active.
      if (originalTxn['is_deleted'] == 1) {
        throw StateError(
          'Linked finance transaction is deleted; restore it before reversing the settlement.',
        );
      }
      if (originalTxn['kind'] != expectedKind ||
          (originalTxn['amount_minor'] as num).toInt() != amount ||
          originalTxn['account_id'] != row['account_id'] ||
          originalTxn['currency_code'] != row['currency_code']) {
        throw StateError(
            'Linked finance transaction does not match this settlement; reversal is blocked.');
      }
      final reverseId = ProfileId.generate().value;
      final originalKind = originalTxn['kind'] as String;
      final reverseKind = originalKind == 'income' ? 'expense' : 'income';
      await txn.insert('money_transactions', {
        'id': reverseId,
        'kind': reverseKind,
        'amount_minor': amount,
        'currency_code': row['currency_code'],
        'occurred_at': now.toIso8601String(),
        'note': 'Reversal of ledger settlement $settlementId',
        'category_id': null,
        'account_id': row['account_id'],
        'destination_account_id': null,
        'counterparty_name': row['party_name'],
        'reference_code': 'ledger-reversal:$settlementId',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      await txn.insert('audit_events', {
        'id': 'txn_$reverseId',
        'entity_type': 'transaction',
        'entity_id': reverseId,
        'action': 'created',
        'occurred_at': now.toIso8601String(),
        'details_json': null,
      });
      await txn.update(
          'ledger_settlements',
          {
            'is_reversed': 1,
            'reversed_at': now.toIso8601String(),
            'reversal_note': reason?.trim(),
          },
          where: 'id = ?',
          whereArgs: [settlementId]);
      await txn.update(
          'ledger_entries',
          {
            'settled_minor': settled - amount,
            'updated_at': now.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [row['ledger_entry_id']]);
      await txn.insert('audit_events', {
        'id': 'settlement_reverse_$reverseId',
        'entity_type': 'ledger_settlement',
        'entity_id': settlementId,
        'action': 'reversed',
        'occurred_at': now.toIso8601String(),
        'details_json': null,
      });
    });
  }

  /// Read-only audit of settlement links and cached entry settlement totals.
  /// Findings are returned for review only; this method never changes records.
  Future<List<Map<String, Object?>>> reconciliationFindings() async {
    _check();
    final findings = <Map<String, Object?>>[];
    final settlements = await database.rawQuery('''
      SELECT s.*, e.direction, e.currency_code, e.party_id,
             t.id AS linked_transaction_id,
             t.kind AS transaction_kind,
             t.amount_minor AS transaction_amount_minor,
             t.account_id AS transaction_account_id,
             t.currency_code AS transaction_currency_code,
             t.reference_code AS transaction_reference_code,
             t.occurred_at AS transaction_occurred_at,
             t.is_deleted AS transaction_is_deleted,
             a.currency_code AS settlement_account_currency,
             a.is_archived AS settlement_account_archived,
             p.name AS party_name
      FROM ledger_settlements s
      JOIN ledger_entries e ON e.id = s.entry_id
      LEFT JOIN money_transactions t ON t.id = s.transaction_id
      LEFT JOIN accounts a ON a.id = s.account_id
      LEFT JOIN ledger_parties p ON p.id = e.party_id
      ORDER BY s.occurred_at DESC, s.id
    ''');
    for (final row in settlements) {
      final settlementId = row['id'] as String;
      final reversed = row['is_reversed'] == 1;
      final expectedKind =
          row['direction'] == 'receivable' ? 'income' : 'expense';
      final amount = (row['amount_minor'] as num).toInt();
      final transactionId = row['transaction_id'] as String?;
      String? issue;
      if (transactionId == null || row['linked_transaction_id'] == null) {
        issue = 'missing_linked_transaction';
      } else if (row['transaction_is_deleted'] == 1) {
        issue = 'linked_transaction_deleted';
      } else if (row['transaction_kind'] != expectedKind ||
          (row['transaction_amount_minor'] as num?)?.toInt() != amount ||
          row['transaction_account_id'] != row['account_id'] ||
          row['transaction_currency_code'] != row['currency_code'] ||
          row['transaction_reference_code'] != 'ledger:$settlementId' ||
          row['transaction_occurred_at'] != row['occurred_at'] ||
          row['account_id'] == null ||
          row['settlement_account_currency'] != row['currency_code'] ||
          row['settlement_account_archived'] == 1) {
        issue = 'linked_transaction_mismatch';
      }
      if (issue != null) {
        findings.add({
          'issue_code': issue,
          'settlement_id': settlementId,
          'entry_id': row['entry_id'],
          'party_name': row['party_name'],
          'currency_code': row['currency_code'],
          'amount_minor': amount,
          'is_reversed': reversed ? 1 : 0,
        });
      }
      if (reversed) {
        final reversals = await database.query(
          'money_transactions',
          where: 'reference_code = ? AND is_deleted = 0',
          whereArgs: ['ledger-reversal:$settlementId'],
        );
        final reverseKind = expectedKind == 'income' ? 'expense' : 'income';
        final validReversals = reversals
            .where((candidate) =>
                candidate['kind'] == reverseKind &&
                (candidate['amount_minor'] as num).toInt() == amount &&
                candidate['account_id'] == row['account_id'] &&
                candidate['currency_code'] == row['currency_code'])
            .length;
        if (reversals.length != 1 || validReversals != 1) {
          findings.add({
            'issue_code': reversals.length > 1
                ? 'duplicate_reversal_transactions'
                : 'missing_or_invalid_reversal_transaction',
            'settlement_id': settlementId,
            'entry_id': row['entry_id'],
            'party_name': row['party_name'],
            'currency_code': row['currency_code'],
            'amount_minor': amount,
            'is_reversed': 1,
          });
        }
      }
    }

    final entries = await database.rawQuery('''
      SELECT e.id, e.party_id, e.currency_code, e.amount_minor,
             e.settled_minor, p.name AS party_name,
             COALESCE((
               SELECT SUM(s.amount_minor)
               FROM ledger_settlements s
               WHERE s.entry_id = e.id AND s.is_reversed = 0
             ), 0) AS active_settlement_total
      FROM ledger_entries e
      LEFT JOIN ledger_parties p ON p.id = e.party_id
    ''');
    for (final entry in entries) {
      final stored = (entry['settled_minor'] as num).toInt();
      final calculated = (entry['active_settlement_total'] as num).toInt();
      final total = (entry['amount_minor'] as num).toInt();
      if (stored != calculated || stored < 0 || stored > total) {
        findings.add({
          'issue_code': stored != calculated
              ? 'entry_settled_total_mismatch'
              : 'entry_settled_total_out_of_range',
          'entry_id': entry['id'],
          'party_name': entry['party_name'],
          'currency_code': entry['currency_code'],
          'amount_minor': stored,
          'calculated_minor': calculated,
          'is_reversed': 0,
        });
      }
    }
    return findings;
  }

  Future<List<Map<String, Object?>>> settlements({String? entryId}) async {
    _check();
    final args = <Object?>[];
    final where = entryId == null ? '' : 'WHERE s.entry_id = ?';
    if (entryId != null) args.add(entryId);
    return database.rawQuery('''
      SELECT s.*, e.party_id, p.name AS party_name,
             a.name AS account_name
      FROM ledger_settlements s
      JOIN ledger_entries e ON e.id = s.entry_id
      JOIN ledger_parties p ON p.id = e.party_id
      LEFT JOIN accounts a ON a.id = s.account_id
      $where
      ORDER BY s.occurred_at DESC, s.id DESC
    ''', args);
  }

  Future<List<Map<String, Object?>>> partyStatement({
    required String partyId,
    DateTime? fromDate,
    DateTime? throughDate,
  }) async {
    _check();
    if (fromDate != null &&
        throughDate != null &&
        throughDate.isBefore(fromDate)) {
      throw ArgumentError('Statement end date cannot be before start date.');
    }
    final entryFilters = <String>['e.party_id = ?'];
    final settlementFilters = <String>['e.party_id = ?', 's.is_reversed = 0'];
    final args = <Object?>[partyId];
    if (fromDate != null) {
      final from = DateTime(fromDate.year, fromDate.month, fromDate.day)
          .toUtc()
          .toIso8601String();
      entryFilters.add('e.entry_date >= ?');
      settlementFilters.add('s.occurred_at >= ?');
      args.add(from);
    }
    final settlementArgs = <Object?>[partyId];
    if (fromDate != null) {
      settlementArgs.add(DateTime(
        fromDate.year,
        fromDate.month,
        fromDate.day,
      ).toUtc().toIso8601String());
    }
    if (throughDate != null) {
      final until = DateTime(
        throughDate.year,
        throughDate.month,
        throughDate.day + 1,
      ).toUtc().toIso8601String();
      entryFilters.add('e.entry_date < ?');
      settlementFilters.add('s.occurred_at < ?');
      args.add(until);
      settlementArgs.add(until);
    }
    return database.rawQuery('''
      SELECT activity.* FROM (
        SELECT e.entry_date AS occurred_at, 'entry' AS activity_type,
               e.direction AS direction, e.amount_minor AS amount_minor,
               e.currency_code AS currency_code, e.note AS note,
               NULL AS account_name, e.id AS source_id
        FROM ledger_entries e
        WHERE ${entryFilters.join(' AND ')}
        UNION ALL
        SELECT s.occurred_at AS occurred_at, 'settlement' AS activity_type,
               e.direction AS direction, s.amount_minor AS amount_minor,
               e.currency_code AS currency_code, s.note AS note,
               a.name AS account_name, s.id AS source_id
        FROM ledger_settlements s
        JOIN ledger_entries e ON e.id = s.entry_id
        LEFT JOIN accounts a ON a.id = s.account_id
        WHERE ${settlementFilters.join(' AND ')}
      ) activity
      ORDER BY occurred_at ASC,
               CASE WHEN activity_type = 'entry' THEN 0 ELSE 1 END ASC,
               source_id ASC
    ''', [...args, ...settlementArgs]);
  }

  Future<List<Map<String, Object?>>> partyOpeningBalances({
    required String partyId,
    required DateTime? fromDate,
  }) async {
    _check();
    if (fromDate == null) return const [];
    final cutoff = DateTime(
      fromDate.year,
      fromDate.month,
      fromDate.day,
    ).toUtc().toIso8601String();
    return database.rawQuery('''
      SELECT e.currency_code, e.direction,
        COALESCE((
          SELECT SUM(e2.amount_minor)
          FROM ledger_entries e2
          WHERE e2.party_id = e.party_id
            AND e2.currency_code = e.currency_code
            AND e2.direction = e.direction
            AND e2.entry_date < ?
        ), 0) - COALESCE((
          SELECT SUM(s.amount_minor)
          FROM ledger_settlements s
          JOIN ledger_entries e3 ON e3.id = s.entry_id
          WHERE s.is_reversed = 0
            AND e3.party_id = e.party_id
            AND e3.currency_code = e.currency_code
            AND e3.direction = e.direction
            AND s.occurred_at < ?
        ), 0) AS opening_minor
      FROM ledger_entries e
      WHERE e.party_id = ?
      GROUP BY e.currency_code, e.direction
      ORDER BY e.currency_code, e.direction
    ''', [cutoff, cutoff, partyId]);
  }

  /// Account-wise settled cash movement, grouped by currency and ledger side.
  /// Only active settlements are counted; reversals are excluded.
  Future<List<Map<String, Object?>>> accountSettlementSummaries() async {
    _check();
    return database.rawQuery('''
      SELECT s.account_id, a.name AS account_name,
             a.is_archived AS account_is_archived,
             e.currency_code, e.direction,
             COUNT(s.id) AS settlement_count,
             COALESCE(SUM(s.amount_minor), 0) AS settled_minor
      FROM ledger_settlements s
      JOIN ledger_entries e ON e.id = s.entry_id
      LEFT JOIN accounts a ON a.id = s.account_id
      WHERE s.is_reversed = 0
      GROUP BY s.account_id, a.name, a.is_archived,
               e.currency_code, e.direction
      ORDER BY a.name COLLATE NOCASE, e.currency_code, e.direction
    ''');
  }

  /// Returns outstanding entries with a due date strictly before the
  /// supplied local calendar date. Buckets use local calendar-day distance.
  /// Entries without a due date are intentionally not classified as overdue.
  Future<List<Map<String, Object?>>> overdueEntryAging({
    required DateTime asOf,
  }) async {
    _check();
    final rows = await database.rawQuery('''
      SELECT e.id AS entry_id, e.party_id, p.name AS party_name,
             e.direction, e.currency_code, e.amount_minor, e.settled_minor,
             e.due_date, e.note
      FROM ledger_entries e
      JOIN ledger_parties p ON p.id = e.party_id
      WHERE p.is_archived = 0
        AND e.due_date IS NOT NULL
        AND e.amount_minor > e.settled_minor
      ORDER BY e.due_date ASC, p.name COLLATE NOCASE
    ''');
    final today = DateTime(asOf.year, asOf.month, asOf.day);
    final aged = <Map<String, Object?>>[];
    for (final row in rows) {
      final dueDate = DateTime.parse(row['due_date'] as String).toLocal();
      final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
      final daysOverdue = today.difference(dueDay).inDays;
      if (daysOverdue <= 0) continue;
      final copy = Map<String, Object?>.from(row);
      copy['outstanding_minor'] = (row['amount_minor'] as num).toInt() -
          (row['settled_minor'] as num).toInt();
      copy['days_overdue'] = daysOverdue;
      copy['aging_bucket'] = daysOverdue <= 30
          ? '1-30'
          : daysOverdue <= 60
              ? '31-60'
              : daysOverdue <= 90
                  ? '61-90'
                  : '90+';
      aged.add(copy);
    }
    return aged;
  }

  /// Returns outstanding entries with a due date strictly before the
  /// supplied local calendar date. Buckets use local calendar-day distance.
  /// Entries without a due date are intentionally not classified as overdue.

  Future<List<Map<String, Object?>>> partySummaries() async {
    _check();
    return database.rawQuery('''
      SELECT p.id AS party_id, p.name AS party_name,
             e.currency_code,
             COUNT(e.id) AS entry_count,
             COALESCE(SUM(CASE WHEN e.direction = 'receivable'
               THEN e.amount_minor - e.settled_minor ELSE 0 END), 0)
               AS receivable_outstanding_minor,
             COALESCE(SUM(CASE WHEN e.direction = 'payable'
               THEN e.amount_minor - e.settled_minor ELSE 0 END), 0)
               AS payable_outstanding_minor,
             COALESCE(SUM(CASE WHEN e.direction = 'receivable'
               THEN e.settled_minor ELSE 0 END), 0)
               AS received_minor,
             COALESCE(SUM(CASE WHEN e.direction = 'payable'
               THEN e.settled_minor ELSE 0 END), 0)
               AS paid_minor
      FROM ledger_parties p
      LEFT JOIN ledger_entries e ON e.party_id = p.id
      WHERE p.is_archived = 0
      GROUP BY p.id, p.name, e.currency_code
      ORDER BY p.name COLLATE NOCASE, e.currency_code
    ''');
  }

  Future<List<Map<String, Object?>>> entries({String? partyId}) async {
    _check();
    final args = <Object?>[];
    final where = partyId == null ? null : 'e.party_id = ?';
    if (partyId != null) args.add(partyId);
    return database.rawQuery(
        '''SELECT e.*, p.name AS party_name FROM ledger_entries e JOIN ledger_parties p ON p.id=e.party_id ${where == null ? '' : 'WHERE $where'} ORDER BY e.entry_date DESC''',
        args);
  }
}
