import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/profile_database.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/features/finance/data/finance_repositories.dart';

class _AccountDatabase implements ProfileDatabaseHandle {
  _AccountDatabase(this.ownerProfileId);
  @override
  final ProfileId ownerProfileId;
  final List<Map<String, Object?>> inserted = [];

  @override
  Future<int> insert(String table, Map<String, Object?> values) async {
    if (table == 'accounts') inserted.add(Map<String, Object?>.from(values));
    return 1;
  }
  @override
  Future<List<Map<String, Object?>>> query(String table,
      {List<String>? columns, String? where, List<Object?>? whereArgs,
      String? orderBy, int? limit}) async => [];
  @override
  Future<T> transaction<T>(Future<T> Function(ProfileDatabaseHandle txn) action) => action(this);
  @override
  Future<int> update(String table, Map<String, Object?> values,
      {required String where, required List<Object?> whereArgs}) async => 0;
  @override
  Future<int> delete(String table,
      {required String where, required List<Object?> whereArgs}) async => 0;
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {}
  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
      [List<Object?>? arguments]) async => [];
  @override
  Future<void> close() async {}
  @override
  Future<void> verifyIntegrity() async {}
}

void main() {
  const profile = ProfileId('profile-accounts');

  test('trims account ID/name and normalizes optional last four digits', () async {
    final db = _AccountDatabase(profile);
    await AccountRepository(profile, db).create(const AccountRecord(
      id: ' bank-1 ', name: '  Main Bank  ', type: 'bank',
      openingBalanceMinor: 125000, accountLast4: ' 1234 ',
    ));
    expect(db.inserted.single['id'], 'bank-1');
    expect(db.inserted.single['name'], 'Main Bank');
    expect(db.inserted.single['account_last4'], '1234');
  });

  test('rejects blank account ID or name without writing', () async {
    final db = _AccountDatabase(profile);
    for (final account in [
      const AccountRecord(id: ' ', name: 'Bank', type: 'bank', openingBalanceMinor: 0),
      const AccountRecord(id: 'bank-2', name: '   ', type: 'bank', openingBalanceMinor: 0),
    ]) {
      await expectLater(AccountRepository(profile, db).create(account), throwsArgumentError);
    }
    expect(db.inserted, isEmpty);
  });

  test('rejects unsupported account type before database insert', () async {
    final db = _AccountDatabase(profile);
    await expectLater(
      AccountRepository(profile, db).create(const AccountRecord(
        id: 'bad-type', name: 'Bank', type: 'wallet', openingBalanceMinor: 0)),
      throwsArgumentError,
    );
    expect(db.inserted, isEmpty);
  });

  test('rejects lowercase or malformed currency and invalid account suffix', () async {
    final db = _AccountDatabase(profile);
    for (final account in [
      const AccountRecord(id: 'bad-currency', name: 'Bank', type: 'bank',
        openingBalanceMinor: 0, currencyCode: 'inr'),
      const AccountRecord(id: 'bad-suffix', name: 'Bank', type: 'bank',
        openingBalanceMinor: 0, accountLast4: '12A4'),
    ]) {
      await expectLater(AccountRepository(profile, db).create(account), throwsArgumentError);
    }
    expect(db.inserted, isEmpty);
  });

  test('accepts each supported account type and separate INR/USD accounts', () async {
    final db = _AccountDatabase(profile);
    for (final entry in [
      ('bank', 'INR'),
      ('cash', 'INR'),
      ('savings', 'INR'),
      ('credit', 'INR'),
      ('other', 'USD'),
    ]) {
      await AccountRepository(profile, db).create(AccountRecord(
        id: 'account-${entry.$1}', name: 'Account ${entry.$1}',
        type: entry.$1, openingBalanceMinor: 0, currencyCode: entry.$2));
    }
    expect(db.inserted, hasLength(5));
    expect(db.inserted.last['currency_code'], 'USD');
  });
}
