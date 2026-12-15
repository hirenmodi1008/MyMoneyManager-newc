import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/profile_database.dart';
import 'package:my_money_manager/core/database/secure_profile_database_provisioner.dart';
import 'package:my_money_manager/core/database/sqlcipher_profile_database_factory.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/security/flutter_secure_profile_key_store.dart';
import 'package:my_money_manager/features/finance/data/finance_repositories.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FlutterSecureProfileKeyStore keyStore;
  late SqlCipherProfileDatabaseFactory databaseFactory;
  late SecureProfileDatabaseProvisioner provisioner;

  setUp(() {
    keyStore = FlutterSecureProfileKeyStore();
    databaseFactory = SqlCipherProfileDatabaseFactory();
    provisioner = SecureProfileDatabaseProvisioner(
      keyStore: keyStore,
      databaseFactory: databaseFactory,
    );
  });

  tearDown(() async {
    await databaseFactory.closeAll();
  });

  testWidgets('creates a SQLCipher database and reopens with its profile key',
      (tester) async {
    final profileId = ProfileId.generate();
    final handle = await provisioner.create(profileId);
    await handle.verifyIntegrity();
    await handle.close();

    final dbPath = '${await cipher.getDatabasesPath()}/p_${profileId.value}.db';
    final file = File(dbPath);
    expect(await file.exists(), isTrue);
    final header = await file
        .openRead(0, 16)
        .fold<List<int>>(<int>[], (all, chunk) => all..addAll(chunk));
    expect(String.fromCharCodes(header), isNot('SQLite format 3\u0000'));

    final reopened = await provisioner.open(profileId);
    await reopened.verifyIntegrity();
    await reopened.close();
    await provisioner.delete(profileId);
  });

  testWidgets('a different profile key cannot open another profile database',
      (tester) async {
    final first = ProfileId.generate();
    final second = ProfileId.generate();
    final firstHandle = await provisioner.create(first);
    await firstHandle.close();
    await keyStore.createWrappedKey(second);
    final secondKey = await keyStore.unwrapDatabaseKey(second);

    await expectLater(
      databaseFactory.open(first, secondKey),
      throwsA(anything),
    );

    await provisioner.delete(first);
    await keyStore.deleteWrappedKey(second);
  });

  testWidgets(
      'persists transaction edit, Bin, restore and audit events in SQLCipher',
      (tester) async {
    final profileId = ProfileId.generate();
    final handle = await provisioner.create(profileId);
    try {
      final accounts = AccountRepository(profileId, handle);
      final transactions = TransactionRepository(profileId, handle);
      await accounts.create(const AccountRecord(
        id: 'cash-main',
        name: 'Cash',
        type: 'cash',
        openingBalanceMinor: 100000,
      ));
      await transactions.create(const MoneyTransactionRecord(
        id: 'txn-real-db-1',
        kind: 'expense',
        amountMinor: 12500,
        occurredAt: '2026-12-03T10:00:00.000Z',
        accountId: 'cash-main',
        note: 'Original note',
      ));
      await transactions.updateDetails(
        id: 'txn-real-db-1',
        amountMinor: 15000,
        occurredAt: '2026-12-02T10:30:00.000Z',
        note: 'Updated note',
      );
      var active = await transactions.list(limit: 20);
      expect(active, hasLength(1));
      expect(active.single['amount_minor'], 15000);
      expect(active.single['occurred_at'], '2026-12-02T10:30:00.000Z');
      expect(active.single['note'], 'Updated note');

      await transactions.softDelete('txn-real-db-1');
      await transactions.softDelete('txn-real-db-1');
      expect(await transactions.list(), isEmpty);
      expect(await transactions.listDeleted(), hasLength(1));
      await transactions.restore('txn-real-db-1');
      active = await transactions.list(limit: 20);
      expect(active, hasLength(1));
      expect(await transactions.listDeleted(), isEmpty);

      final audit = await handle.query(
        'audit_events',
        columns: ['action'],
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['transaction', 'txn-real-db-1'],
      );
      expect(
          audit.map((row) => row['action']).toSet(),
          containsAll(
              ['created', 'details_updated', 'soft_deleted', 'restored']));
      expect(
          audit.where((row) => row['action'] == 'soft_deleted'), hasLength(1));

      await handle.close();
      final reopened = await provisioner.open(profileId);
      final persistedTransaction = await reopened.query(
        'money_transactions',
        where: 'id = ?',
        whereArgs: ['txn-real-db-1'],
        limit: 1,
      );
      final persistedAudit = await reopened.query(
        'audit_events',
        where: 'entity_id = ?',
        whereArgs: ['txn-real-db-1'],
      );
      expect(persistedTransaction.single['is_deleted'], 0);
      expect(persistedTransaction.single['amount_minor'], 15000);
      expect(persistedAudit, hasLength(4));
      await reopened.close();
    } finally {
      await databaseFactory.closeAll();
      await provisioner.delete(profileId);
    }
  });

  testWidgets('rolls back transaction deletion when audit insert fails',
      (tester) async {
    final profileId = ProfileId.generate();
    final handle = await provisioner.create(profileId);
    try {
      final accounts = AccountRepository(profileId, handle);
      final transactions = TransactionRepository(profileId, handle);
      await accounts.create(const AccountRecord(
        id: 'cash-rollback',
        name: 'Cash',
        type: 'cash',
        openingBalanceMinor: 0,
      ));
      await transactions.create(const MoneyTransactionRecord(
        id: 'txn-rollback-1',
        kind: 'expense',
        amountMinor: 500,
        occurredAt: '2026-12-03T11:00:00.000Z',
        accountId: 'cash-rollback',
      ));
      await handle.execute("""
        CREATE TRIGGER reject_soft_delete_audit
        BEFORE INSERT ON audit_events
        WHEN NEW.action = 'soft_deleted'
        BEGIN
          SELECT RAISE(ABORT, 'forced audit failure');
        END
      """);

      await expectLater(
        transactions.softDelete('txn-rollback-1'),
        throwsA(anything),
      );
      final row = await handle.query(
        'money_transactions',
        columns: ['is_deleted'],
        where: 'id = ?',
        whereArgs: ['txn-rollback-1'],
        limit: 1,
      );
      expect(row.single['is_deleted'], 0);
      final audit = await handle.query(
        'audit_events',
        columns: ['action'],
        where: 'entity_id = ? AND action = ?',
        whereArgs: ['txn-rollback-1', 'soft_deleted'],
      );
      expect(audit, isEmpty);
      await handle.execute('DROP TRIGGER reject_soft_delete_audit');
    } finally {
      await databaseFactory.closeAll();
      await provisioner.delete(profileId);
    }
  });

  testWidgets('keeps transactions isolated between two encrypted profiles',
      (tester) async {
    final firstProfile = ProfileId.generate();
    final secondProfile = ProfileId.generate();
    final firstHandle = await provisioner.create(firstProfile);
    final secondHandle = await provisioner.create(secondProfile);
    try {
      for (final handle in [firstHandle, secondHandle]) {
        await AccountRepository(handle.ownerProfileId, handle).create(
          const AccountRecord(
            id: 'shared-account-id',
            name: 'Cash',
            type: 'cash',
            openingBalanceMinor: 0,
          ),
        );
      }

      await CategoryRepository(firstProfile, firstHandle).create(
        const CategoryRecord(
          id: 'same-category-id',
          name: 'Personal groceries',
          kind: 'expense',
        ),
      );
      await CategoryRepository(secondProfile, secondHandle).create(
        const CategoryRecord(
          id: 'same-category-id',
          name: 'Shop inventory',
          kind: 'expense',
        ),
      );

      await TransactionRepository(firstProfile, firstHandle).create(
        const MoneyTransactionRecord(
          id: 'same-transaction-id',
          kind: 'expense',
          amountMinor: 111,
          occurredAt: '2026-12-03T12:00:00.000Z',
          accountId: 'shared-account-id',
          categoryId: 'same-category-id',
          note: 'First profile only',
        ),
      );
      await TransactionRepository(secondProfile, secondHandle).create(
        const MoneyTransactionRecord(
          id: 'same-transaction-id',
          kind: 'expense',
          amountMinor: 222,
          occurredAt: '2026-12-03T12:00:00.000Z',
          accountId: 'shared-account-id',
          categoryId: 'same-category-id',
          note: 'Second profile only',
        ),
      );

      final firstCategories =
          await CategoryRepository(firstProfile, firstHandle).listAll();
      final secondCategories =
          await CategoryRepository(secondProfile, secondHandle).listAll();
      expect(firstCategories.single['name'], 'Personal groceries');
      expect(secondCategories.single['name'], 'Shop inventory');

      final firstRows = await TransactionRepository(
        firstProfile,
        firstHandle,
      ).list(limit: 10);
      final secondRows = await TransactionRepository(
        secondProfile,
        secondHandle,
      ).list(limit: 10);

      expect(firstRows, hasLength(1));
      expect(secondRows, hasLength(1));
      expect(firstRows.single['amount_minor'], 111);
      expect(secondRows.single['amount_minor'], 222);
      expect(firstRows.single['note'], 'First profile only');
      expect(secondRows.single['note'], 'Second profile only');

      await expectLater(
        TransactionRepository(secondProfile, firstHandle).list(limit: 10),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        CategoryRepository(secondProfile, firstHandle).listAll(),
        throwsA(isA<StateError>()),
      );

      // Verify that both independently encrypted profile files retain their
      // own category and transaction rows after close and reopen.
      await firstHandle.close();
      await secondHandle.close();
      final reopenedFirst = await provisioner.open(firstProfile);
      final reopenedSecond = await provisioner.open(secondProfile);
      final persistedFirstCategories =
          await CategoryRepository(firstProfile, reopenedFirst).listAll();
      final persistedSecondCategories =
          await CategoryRepository(secondProfile, reopenedSecond).listAll();
      final persistedFirstRows =
          await TransactionRepository(firstProfile, reopenedFirst).list();
      final persistedSecondRows =
          await TransactionRepository(secondProfile, reopenedSecond).list();
      expect(persistedFirstCategories.single['name'], 'Personal groceries');
      expect(persistedSecondCategories.single['name'], 'Shop inventory');
      expect(persistedFirstRows.single['amount_minor'], 111);
      expect(persistedSecondRows.single['amount_minor'], 222);
      await reopenedFirst.close();
      await reopenedSecond.close();
    } finally {
      await databaseFactory.closeAll();
      await provisioner.delete(firstProfile);
      await provisioner.delete(secondProfile);
    }
  });

  testWidgets(
      'rejects an unrelated 256-bit key for an existing profile database',
      (tester) async {
    final profileId = ProfileId.generate();
    final handle = await provisioner.create(profileId);
    await handle.close();
    try {
      await expectLater(
        databaseFactory.open(profileId, List<int>.filled(32, 0xA5)),
        throwsA(anything),
      );
      expect(await databaseFactory.databaseFileExists(profileId), isTrue);
    } finally {
      await databaseFactory.closeAll();
      await provisioner.delete(profileId);
    }
  });

  testWidgets('coalesces simultaneous opens into one profile database handle',
      (tester) async {
    final profileId = ProfileId.generate();
    final created = await provisioner.create(profileId);
    await created.close();
    final key = await keyStore.unwrapDatabaseKey(profileId);

    try {
      final handles = await Future.wait(
        List.generate(8, (_) => databaseFactory.open(profileId, key)),
      );
      expect(handles, hasLength(8));
      for (final handle in handles.skip(1)) {
        expect(identical(handle, handles.first), isTrue);
      }
      await handles.first.close();
    } finally {
      await databaseFactory.closeAll();
      await provisioner.delete(profileId);
      await keyStore.deleteWrappedKey(profileId);
    }
  });

  testWidgets(
      'serializes concurrent transaction writes without losing rows or audit events',
      (tester) async {
    final profileId = ProfileId.generate();
    final handle = await provisioner.create(profileId);
    try {
      await AccountRepository(profileId, handle).create(
        const AccountRecord(
          id: 'cash-concurrent',
          name: 'Cash',
          type: 'cash',
          openingBalanceMinor: 0,
        ),
      );
      final repository = TransactionRepository(profileId, handle);
      const writeCount = 24;
      await Future.wait(List.generate(writeCount, (index) {
        return repository.create(MoneyTransactionRecord(
          id: 'txn-concurrent-$index',
          kind: 'expense',
          amountMinor: index + 1,
          occurredAt: '2026-12-03T13:00:00.000Z',
          accountId: 'cash-concurrent',
          note: 'Concurrent write $index',
        ));
      }));

      final transactions = await repository.list(limit: 100);
      final audit = await handle.query(
        'audit_events',
        columns: ['id'],
        where: "entity_type = ? AND action = ?",
        whereArgs: ['transaction', 'created'],
      );
      expect(transactions, hasLength(writeCount));
      expect(audit, hasLength(writeCount));
      expect(
        transactions.map((row) => row['id']).toSet(),
        hasLength(writeCount),
      );
    } finally {
      await databaseFactory.closeAll();
      await provisioner.delete(profileId);
    }
  });

  testWidgets('upgrades a real encrypted version 6 database to version 7',
      (tester) async {
    final profileId = ProfileId.generate();
    await keyStore.createWrappedKey(profileId);
    final key = await keyStore.unwrapDatabaseKey(profileId);
    final dbPath = '${await cipher.getDatabasesPath()}/p_${profileId.value}.db';

    try {
      final legacy = await cipher.openDatabase(
        dbPath,
        password: base64UrlEncode(key),
        version: 6,
        onCreate: (database, version) async {
          await database.execute('''
            CREATE TABLE mmm_profile_metadata (
              profile_id TEXT PRIMARY KEY NOT NULL,
              schema_version INTEGER NOT NULL
            )
          ''');
          await database.insert('mmm_profile_metadata', {
            'profile_id': profileId.value,
            'schema_version': 6,
          });
          await database.execute('''
            CREATE TABLE money_transactions (
              id TEXT PRIMARY KEY NOT NULL,
              occurred_at TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
          await database.execute('''
            CREATE INDEX idx_txn_history_order
            ON money_transactions(occurred_at DESC, created_at DESC)
          ''');
          await database.insert('money_transactions', {
            'id': 'legacy-v6-row',
            'occurred_at': '2026-12-01T00:00:00.000Z',
            'created_at': '2026-12-01T00:00:00.000Z',
          });
        },
      );
      await legacy.close();

      final migrated = await databaseFactory.open(profileId, key);
      try {
        final indexes = await migrated.rawQuery('''
          SELECT name, sql FROM sqlite_master
          WHERE type = 'index' AND tbl_name = 'money_transactions'
        ''');
        expect(
          indexes.any((row) =>
              row['name'] == 'idx_txn_history_stable_order' &&
              (row['sql'] as String).contains(
                'occurred_at DESC, created_at DESC, id DESC',
              )),
          isTrue,
        );
        expect(
          indexes.any((row) => row['name'] == 'idx_txn_history_order'),
          isFalse,
        );
        final preserved = await migrated.query(
          'money_transactions',
          where: 'id = ?',
          whereArgs: ['legacy-v6-row'],
        );
        expect(preserved, hasLength(1));
        final metadata = await migrated.query(
          'mmm_profile_metadata',
          columns: ['schema_version'],
        );
        expect(metadata.single['schema_version'], 7);
        await migrated.verifyIntegrity();
      } finally {
        await migrated.close();
      }
    } finally {
      await databaseFactory.closeAll();
      await databaseFactory.delete(profileId);
      await keyStore.deleteWrappedKey(profileId);
    }
  });

  testWidgets('closeAll waits for and invalidates live profile handles',
      (tester) async {
    final profileId = ProfileId.generate();
    final handle = await provisioner.create(profileId);
    try {
      await databaseFactory.closeAll();
      expect(databaseFactory.openHandlesCount, 0);
      await expectLater(
        handle.query('money_transactions'),
        throwsA(isA<StateError>()),
      );

      final reopened = await provisioner.open(profileId);
      expect(reopened.ownerProfileId, profileId);
      await reopened.verifyIntegrity();
      await reopened.close();
    } finally {
      await databaseFactory.closeAll();
      await provisioner.delete(profileId);
    }
  });

  testWidgets('deleting an open profile closes its handle before removing file',
      (tester) async {
    final profileId = ProfileId.generate();
    final handle = await provisioner.create(profileId);
    try {
      expect(await databaseFactory.databaseFileExists(profileId), isTrue);
      await databaseFactory.delete(profileId);
      expect(await databaseFactory.databaseFileExists(profileId), isFalse);
      await expectLater(
        handle.query('money_transactions'),
        throwsA(isA<StateError>()),
      );
      expect(databaseFactory.openHandlesCount, 0);
    } finally {
      await databaseFactory.closeAll();
      if (await databaseFactory.databaseFileExists(profileId)) {
        await databaseFactory.delete(profileId);
      }
      await keyStore.deleteWrappedKey(profileId);
    }
  });

  testWidgets(
      'delete cancels an in-flight open before removing the profile file',
      (tester) async {
    final profileId = ProfileId.generate();
    final created = await provisioner.create(profileId);
    await created.close();
    final key = await keyStore.unwrapDatabaseKey(profileId);
    final opening = databaseFactory.open(profileId, key);

    await databaseFactory.delete(profileId);
    await expectLater(opening, throwsA(anything));
    expect(await databaseFactory.databaseFileExists(profileId), isFalse);
    expect(databaseFactory.openHandlesCount, 0);
    await keyStore.deleteWrappedKey(profileId);
  });

  testWidgets('app lock during a pending open leaves no live SQLCipher handle',
      (tester) async {
    final profileId = ProfileId.generate();
    final created = await provisioner.create(profileId);
    await created.close();
    final key = await keyStore.unwrapDatabaseKey(profileId);

    final opening = databaseFactory.open(profileId, key);
    await databaseFactory.closeAll();

    ProfileDatabaseHandle? result;
    try {
      result = await opening;
    } catch (_) {
      // A lifecycle cancellation may reject the open instead of returning a
      // handle. Either outcome must leave the factory with no live handles.
    }
    expect(databaseFactory.openHandlesCount, 0);
    if (result != null) {
      await expectLater(
        result.query('money_transactions'),
        throwsA(isA<StateError>()),
      );
    }

    final reopened = await provisioner.open(profileId);
    await reopened.verifyIntegrity();
    await reopened.close();
    await provisioner.delete(profileId);
  });
}
