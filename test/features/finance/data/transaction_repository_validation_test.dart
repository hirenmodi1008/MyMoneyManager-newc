import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/profile_database.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/features/finance/data/finance_repositories.dart';

class _FakeDatabase implements ProfileDatabaseHandle {
  _FakeDatabase(this.ownerProfileId,
      {Map<String, Map<String, Object?>> accounts = const {},
      Map<String, Map<String, Object?>> categories = const {},
      Map<String, Map<String, Object?>> transactions = const {}})
      : accounts = {
          for (final entry in accounts.entries)
            entry.key: Map<String, Object?>.from(entry.value),
        },
        categories = {
          for (final entry in categories.entries)
            entry.key: Map<String, Object?>.from(entry.value),
        },
        transactions = {
          for (final entry in transactions.entries)
            entry.key: Map<String, Object?>.from(entry.value),
        };

  @override
  final ProfileId ownerProfileId;
  final Map<String, Map<String, Object?>> accounts;
  final Map<String, Map<String, Object?>> categories;
  final Map<String, Map<String, Object?>> transactions;
  final List<Map<String, Object?>> inserted = [];
  final List<Map<String, Object?>> updates = [];
  int transactionCount = 0;
  bool failOnAuditInsert = false;

  @override
  Future<T> transaction<T>(
      Future<T> Function(ProfileDatabaseHandle txn) action) async {
    transactionCount++;
    final accountSnapshot = {
      for (final entry in accounts.entries)
        entry.key: Map<String, Object?>.from(entry.value),
    };
    final categorySnapshot = {
      for (final entry in categories.entries)
        entry.key: Map<String, Object?>.from(entry.value),
    };
    final transactionSnapshot = {
      for (final entry in transactions.entries)
        entry.key: Map<String, Object?>.from(entry.value),
    };
    final insertedLength = inserted.length;
    final updatesLength = updates.length;
    try {
      return await action(this);
    } catch (_) {
      accounts
        ..clear()
        ..addAll(accountSnapshot);
      categories
        ..clear()
        ..addAll(categorySnapshot);
      transactions
        ..clear()
        ..addAll(transactionSnapshot);
      inserted.removeRange(insertedLength, inserted.length);
      updates.removeRange(updatesLength, updates.length);
      rethrow;
    }
  }

  @override
  Future<List<Map<String, Object?>>> query(String table,
      {List<String>? columns,
      String? where,
      List<Object?>? whereArgs,
      String? orderBy,
      int? limit}) async {
    final records = table == 'accounts'
        ? accounts
        : table == 'categories'
            ? categories
            : table == 'money_transactions'
                ? transactions
                : const <String, Map<String, Object?>>{};
    final record = records[whereArgs?.first.toString()];
    if (record == null) return [];
    return [record];
  }

  @override
  Future<int> insert(String table, Map<String, Object?> values) async {
    if (table == 'audit_events' && failOnAuditInsert) {
      throw StateError('Injected audit insert failure.');
    }
    inserted.add({'table': table, ...values});
    return 1;
  }

  @override
  Future<void> close() async {}
  @override
  Future<void> verifyIntegrity() async {}
  @override
  Future<int> update(String table, Map<String, Object?> values,
      {required String where, required List<Object?> whereArgs}) async {
    updates.add(
        {'table': table, ...values, 'where': where, 'whereArgs': whereArgs});
    final id = whereArgs.first.toString();
    final record = table == 'money_transactions' ? transactions[id] : null;
    if (record != null) record.addAll(values);
    return record == null ? 0 : 1;
  }

  @override
  Future<int> delete(String table,
          {required String where, required List<Object?> whereArgs}) async =>
      0;
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {}
  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) async =>
      [];
}

void main() {
  const profile = ProfileId('profile-a');
  const otherProfile = ProfileId('profile-b');
  const transfer = MoneyTransactionRecord(
    id: 'transfer-1',
    kind: 'transfer',
    amountMinor: 12500,
    occurredAt: '2026-12-03T12:00:00.000Z',
    accountId: 'cash',
    destinationAccountId: 'bank',
    currencyCode: 'INR',
  );

  Map<String, Object?> account(String id,
          {String currency = 'INR', int archived = 0}) =>
      {
        'id': id,
        'currency_code': currency,
        'is_archived': archived,
      };

  Map<String, Object?> category(String kind, {int archived = 0}) => {
        'id': 'category-1',
        'kind': kind,
        'is_archived': archived,
      };

  test('valid transfer writes one transaction row and one audit event',
      () async {
    final db = _FakeDatabase(profile, accounts: {
      'cash': account('cash'),
      'bank': account('bank'),
    });
    await TransactionRepository(profile, db).create(transfer);

    expect(db.transactionCount, 1);
    expect(db.inserted.where((row) => row['table'] == 'money_transactions'),
        hasLength(1));
    expect(db.inserted.where((row) => row['table'] == 'audit_events'),
        hasLength(1));
    final row =
        db.inserted.firstWhere((row) => row['table'] == 'money_transactions');
    expect(row['account_id'], 'cash');
    expect(row['destination_account_id'], 'bank');
    expect(row['kind'], 'transfer');
  });

  test(
      'rejects a repeated transaction ID before writing transaction or audit rows',
      () async {
    final db = _FakeDatabase(
      profile,
      accounts: {'cash': account('cash'), 'bank': account('bank')},
      transactions: {
        transfer.id: {'id': transfer.id, 'kind': 'transfer'},
      },
    );

    await expectLater(
      TransactionRepository(profile, db).create(transfer),
      throwsA(isA<StateError>().having(
        (error) => error.message,
        'message',
        'Transaction ID already exists.',
      )),
    );

    expect(db.transactionCount, 1);
    expect(db.inserted, isEmpty);
  });

  test('rejects a blank transaction ID before opening a database transaction',
      () async {
    final db = _FakeDatabase(profile, accounts: {'cash': account('cash')});
    const invalid = MoneyTransactionRecord(
      id: '   ',
      kind: 'expense',
      amountMinor: 100,
      occurredAt: '2026-12-03T12:00:00.000Z',
      accountId: 'cash',
    );

    await expectLater(
      TransactionRepository(profile, db).create(invalid),
      throwsArgumentError,
    );
    expect(db.transactionCount, 0);
    expect(db.inserted, isEmpty);
  });

  test('rejects transfer when source account is missing', () async {
    final db = _FakeDatabase(profile, accounts: {'bank': account('bank')});
    await expectLater(
        TransactionRepository(profile, db).create(transfer), throwsStateError);
    expect(db.inserted, isEmpty);
  });

  test('rejects transfer to archived destination', () async {
    final db = _FakeDatabase(profile, accounts: {
      'cash': account('cash'),
      'bank': account('bank', archived: 1),
    });
    await expectLater(
        TransactionRepository(profile, db).create(transfer), throwsStateError);
    expect(db.inserted, isEmpty);
  });

  test('rejects transfer between accounts with different currencies', () async {
    final db = _FakeDatabase(profile, accounts: {
      'cash': account('cash'),
      'bank': account('bank', currency: 'USD'),
    });
    await expectLater(
        TransactionRepository(profile, db).create(transfer), throwsStateError);
    expect(db.inserted, isEmpty);
  });

  test('rejects cross-profile database handle before starting transaction',
      () async {
    final db = _FakeDatabase(otherProfile, accounts: {
      'cash': account('cash'),
      'bank': account('bank'),
    });
    await expectLater(
        TransactionRepository(profile, db).create(transfer), throwsStateError);
    expect(db.transactionCount, 0);
    expect(db.inserted, isEmpty);
  });

  test('rejects same-account transfer before database access', () async {
    final db = _FakeDatabase(profile, accounts: {'cash': account('cash')});
    final invalid = MoneyTransactionRecord(
      id: transfer.id,
      kind: transfer.kind,
      amountMinor: transfer.amountMinor,
      occurredAt: transfer.occurredAt,
      accountId: 'cash',
      destinationAccountId: 'cash',
    );
    await expectLater(TransactionRepository(profile, db).create(invalid),
        throwsArgumentError);
    expect(db.transactionCount, 0);
    expect(db.inserted, isEmpty);
  });

  test('rejects zero and negative transaction amounts before database access',
      () async {
    for (final amount in [0, -1]) {
      final db = _FakeDatabase(profile, accounts: {'cash': account('cash')});
      final invalid = MoneyTransactionRecord(
        id: 'invalid-$amount',
        kind: 'expense',
        amountMinor: amount,
        occurredAt: transfer.occurredAt,
        accountId: 'cash',
      );
      await expectLater(TransactionRepository(profile, db).create(invalid),
          throwsArgumentError);
      expect(db.transactionCount, 0);
      expect(db.inserted, isEmpty);
    }
  });

  test('rejects unsupported transaction kind before database access', () async {
    final db = _FakeDatabase(profile);
    final invalid = MoneyTransactionRecord(
      id: 'invalid-kind',
      kind: 'adjustment',
      amountMinor: 100,
      occurredAt: transfer.occurredAt,
      accountId: 'cash',
    );
    await expectLater(TransactionRepository(profile, db).create(invalid),
        throwsArgumentError);
    expect(db.transactionCount, 0);
    expect(db.inserted, isEmpty);
  });

  test('rejects transfer with a category before database access', () async {
    final db = _FakeDatabase(profile);
    final invalid = MoneyTransactionRecord(
      id: 'transfer-category',
      kind: 'transfer',
      amountMinor: 100,
      occurredAt: transfer.occurredAt,
      accountId: 'cash',
      destinationAccountId: 'bank',
      categoryId: 'category-1',
    );
    await expectLater(TransactionRepository(profile, db).create(invalid),
        throwsArgumentError);
    expect(db.transactionCount, 0);
    expect(db.inserted, isEmpty);
  });

  test('rejects income or expense with a destination account', () async {
    final db = _FakeDatabase(profile);
    final invalid = MoneyTransactionRecord(
      id: 'income-destination',
      kind: 'income',
      amountMinor: 100,
      occurredAt: transfer.occurredAt,
      accountId: 'cash',
      destinationAccountId: 'bank',
    );
    await expectLater(TransactionRepository(profile, db).create(invalid),
        throwsArgumentError);
    expect(db.transactionCount, 0);
    expect(db.inserted, isEmpty);
  });

  test('rejects category whose kind does not match transaction kind', () async {
    final db = _FakeDatabase(
      profile,
      accounts: {'cash': account('cash')},
      categories: {'category-1': category('income')},
    );
    final invalid = MoneyTransactionRecord(
      id: 'expense-wrong-category',
      kind: 'expense',
      amountMinor: 100,
      occurredAt: transfer.occurredAt,
      accountId: 'cash',
      categoryId: 'category-1',
    );
    await expectLater(
        TransactionRepository(profile, db).create(invalid), throwsStateError);
    expect(db.inserted, isEmpty);
  });

  test('rejects archived category', () async {
    final db = _FakeDatabase(
      profile,
      accounts: {'cash': account('cash')},
      categories: {'category-1': category('expense', archived: 1)},
    );
    final invalid = MoneyTransactionRecord(
      id: 'expense-archived-category',
      kind: 'expense',
      amountMinor: 100,
      occurredAt: transfer.occurredAt,
      accountId: 'cash',
      categoryId: 'category-1',
    );
    await expectLater(
        TransactionRepository(profile, db).create(invalid), throwsStateError);
    expect(db.inserted, isEmpty);
  });

  test('editing an active transaction updates details and appends audit event',
      () async {
    final db = _FakeDatabase(profile, transactions: {
      'expense-1': {
        'id': 'expense-1',
        'is_deleted': 0,
        'amount_minor': 500,
        'occurred_at': '2026-12-01T10:00:00Z',
        'note': 'Old note',
      },
    });
    await TransactionRepository(profile, db).updateDetails(
      id: 'expense-1',
      amountMinor: 725,
      occurredAt: '2026-12-02T11:30:00Z',
      note: 'Updated note',
    );
    expect(db.transactionCount, 1);
    expect(db.transactions['expense-1'], containsPair('amount_minor', 725));
    expect(db.transactions['expense-1'],
        containsPair('occurred_at', '2026-12-02T11:30:00Z'));
    expect(db.transactions['expense-1'], containsPair('note', 'Updated note'));
    expect(db.inserted.where((row) => row['table'] == 'audit_events'),
        hasLength(1));
    expect(db.inserted.last['action'], 'details_updated');
  });

  test('editing rejects zero or negative amount without database transaction',
      () async {
    final db = _FakeDatabase(profile);
    for (final amount in [0, -10]) {
      await expectLater(
          TransactionRepository(profile, db).updateDetails(
            id: 'expense-1',
            amountMinor: amount,
            occurredAt: '2026-12-02T11:30:00Z',
            note: null,
          ),
          throwsArgumentError);
    }
    expect(db.transactionCount, 0);
    expect(db.updates, isEmpty);
    expect(db.inserted, isEmpty);
  });

  test('editing a missing or deleted transaction is rejected', () async {
    final db = _FakeDatabase(profile, transactions: {
      'deleted-1': {'id': 'deleted-1', 'is_deleted': 1},
    });
    for (final id in ['missing', 'deleted-1']) {
      await expectLater(
          TransactionRepository(profile, db).updateDetails(
            id: id,
            amountMinor: 100,
            occurredAt: '2026-12-02T11:30:00Z',
            note: null,
          ),
          throwsStateError);
    }
    expect(db.updates, isEmpty);
    expect(db.inserted, isEmpty);
  });

  test('soft delete marks an active transaction and records audit event',
      () async {
    final db = _FakeDatabase(profile, transactions: {
      'expense-1': {'id': 'expense-1', 'is_deleted': 0},
    });
    await TransactionRepository(profile, db).softDelete('expense-1');
    expect(db.transactions['expense-1'], containsPair('is_deleted', 1));
    expect(db.inserted.where((row) => row['table'] == 'audit_events'),
        hasLength(1));
    expect(db.inserted.last['action'], 'soft_deleted');
  });

  test('soft deleting an already deleted transaction is idempotent', () async {
    final db = _FakeDatabase(profile, transactions: {
      'expense-1': {'id': 'expense-1', 'is_deleted': 1},
    });
    await TransactionRepository(profile, db).softDelete('expense-1');
    expect(db.updates, isEmpty);
    expect(db.inserted, isEmpty);
  });

  test(
      'restoring a deleted transaction clears bin flag and records audit event',
      () async {
    final db = _FakeDatabase(profile, transactions: {
      'expense-1': {'id': 'expense-1', 'is_deleted': 1},
    });
    await TransactionRepository(profile, db).restore('expense-1');
    expect(db.transactions['expense-1'], containsPair('is_deleted', 0));
    expect(db.inserted.where((row) => row['table'] == 'audit_events'),
        hasLength(1));
    expect(db.inserted.last['action'], 'restored');
  });

  test('create rolls back the transaction row when its audit insert fails',
      () async {
    final db = _FakeDatabase(
      profile,
      accounts: {'cash': account('cash'), 'bank': account('bank')},
    )..failOnAuditInsert = true;

    await expectLater(
      TransactionRepository(profile, db).create(transfer),
      throwsA(isA<StateError>()),
    );

    expect(db.inserted, isEmpty);
    expect(db.transactions, isEmpty);
    expect(db.transactionCount, 1);
  });

  test('edit rolls back changed transaction fields when audit insert fails',
      () async {
    final original = {
      'id': 'expense-1',
      'is_deleted': 0,
      'amount_minor': 500,
      'occurred_at': '2026-12-01T10:00:00Z',
      'note': 'Original',
    };
    final db = _FakeDatabase(profile, transactions: {
      'expense-1': Map<String, Object?>.from(original),
    })
      ..failOnAuditInsert = true;

    await expectLater(
      TransactionRepository(profile, db).updateDetails(
        id: 'expense-1',
        amountMinor: 900,
        occurredAt: '2026-12-02T11:30:00Z',
        note: 'Changed',
      ),
      throwsA(isA<StateError>()),
    );

    expect(db.transactions['expense-1'], original);
    expect(db.updates, isEmpty);
    expect(db.inserted, isEmpty);
  });

  test('soft delete rolls back deleted flag when audit insert fails', () async {
    final original = {'id': 'expense-1', 'is_deleted': 0};
    final db = _FakeDatabase(profile, transactions: {
      'expense-1': Map<String, Object?>.from(original),
    })
      ..failOnAuditInsert = true;

    await expectLater(
      TransactionRepository(profile, db).softDelete('expense-1'),
      throwsA(isA<StateError>()),
    );

    expect(db.transactions['expense-1'], original);
    expect(db.updates, isEmpty);
    expect(db.inserted, isEmpty);
  });

  test('restore rolls back restored flag when audit insert fails', () async {
    final original = {'id': 'expense-1', 'is_deleted': 1};
    final db = _FakeDatabase(profile, transactions: {
      'expense-1': Map<String, Object?>.from(original),
    })
      ..failOnAuditInsert = true;

    await expectLater(
      TransactionRepository(profile, db).restore('expense-1'),
      throwsA(isA<StateError>()),
    );

    expect(db.transactions['expense-1'], original);
    expect(db.updates, isEmpty);
    expect(db.inserted, isEmpty);
  });

  test('restoring an active or missing transaction is rejected', () async {
    final db = _FakeDatabase(profile, transactions: {
      'active-1': {'id': 'active-1', 'is_deleted': 0},
    });
    for (final id in ['active-1', 'missing']) {
      await expectLater(
          TransactionRepository(profile, db).restore(id), throwsStateError);
    }
    expect(db.updates, isEmpty);
    expect(db.inserted, isEmpty);
  });
}
