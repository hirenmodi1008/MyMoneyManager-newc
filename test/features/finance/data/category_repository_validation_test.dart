import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/profile_database.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/features/finance/data/finance_repositories.dart';

class _CategoryDatabase implements ProfileDatabaseHandle {
  _CategoryDatabase(this.ownerProfileId, {List<Map<String, Object?>> seed = const []}) {
    for (final row in seed) {
      categories[row['id'] as String] = Map<String, Object?>.from(row);
    }
  }

  @override
  final ProfileId ownerProfileId;
  final Map<String, Map<String, Object?>> categories = {};
  final List<Map<String, Object?>> inserted = [];

  @override
  Future<List<Map<String, Object?>>> query(String table,
      {List<String>? columns, String? where, List<Object?>? whereArgs,
      String? orderBy, int? limit}) async {
    if (table != 'categories') return [];
    Iterable<Map<String, Object?>> rows = categories.values;
    if (where == 'id = ?') {
      rows = rows.where((row) => row['id'] == whereArgs?.first);
    } else if (where?.contains('name = ?') == true) {
      rows = rows.where((row) =>
          row['kind'] == whereArgs?[0] && row['is_archived'] == 0 &&
          (row['name'] as String).toLowerCase() ==
              (whereArgs?[1] as String).toLowerCase());
    }
    final result = rows.map((row) => Map<String, Object?>.from(row)).toList();
    return limit == null ? result : result.take(limit).toList();
  }

  @override
  Future<int> insert(String table, Map<String, Object?> values) async {
    if (table == 'categories') {
      final row = Map<String, Object?>.from(values);
      categories[row['id'] as String] = row;
      inserted.add(row);
    }
    return 1;
  }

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
  const profile = ProfileId('profile-categories');

  test('trims category names before persisting', () async {
    final db = _CategoryDatabase(profile);
    await CategoryRepository(profile, db).create(const CategoryRecord(
      id: 'custom-food', name: '  Dining  ', kind: 'expense'));
    expect(db.categories['custom-food']?['name'], 'Dining');
  });

  test('rejects blank category names and IDs without writing', () async {
    final db = _CategoryDatabase(profile);
    for (final category in [
      const CategoryRecord(id: 'blank-name', name: '   ', kind: 'expense'),
      const CategoryRecord(id: '  ', name: 'Valid', kind: 'expense'),
    ]) {
      await expectLater(CategoryRepository(profile, db).create(category), throwsArgumentError);
    }
    expect(db.inserted, isEmpty);
  });

  test('rejects case-insensitive duplicate active names in the same tree', () async {
    final db = _CategoryDatabase(profile, seed: [
      {'id': 'food', 'name': 'Food', 'kind': 'expense', 'parent_id': null, 'is_archived': 0},
    ]);
    await expectLater(
      CategoryRepository(profile, db).create(const CategoryRecord(
        id: 'food-copy', name: '  fOoD ', kind: 'expense')),
      throwsA(isA<StateError>()),
    );
    expect(db.inserted, isEmpty);
  });

  test('same name is allowed under a different parent or category kind', () async {
    final db = _CategoryDatabase(profile, seed: [
      {'id': 'food', 'name': 'Food', 'kind': 'expense', 'parent_id': null, 'is_archived': 0},
      {'id': 'expense-root', 'name': 'Other', 'kind': 'expense', 'parent_id': null, 'is_archived': 0},
    ]);
    await CategoryRepository(profile, db).create(const CategoryRecord(
      id: 'food-other', name: 'Other', kind: 'expense', parentId: 'food'));
    await CategoryRepository(profile, db).create(const CategoryRecord(
      id: 'income-other', name: 'Other', kind: 'income'));
    expect(db.categories['food-other']?['parent_id'], 'food');
    expect(db.categories['income-other']?['kind'], 'income');
    expect(db.inserted, hasLength(2));
  });

  test('rejects missing, archived, wrong-kind or nested subcategory parent', () async {
    final db = _CategoryDatabase(profile, seed: [
      {'id': 'archived', 'name': 'Archived', 'kind': 'expense', 'parent_id': null, 'is_archived': 1},
      {'id': 'income', 'name': 'Income', 'kind': 'income', 'parent_id': null, 'is_archived': 0},
      {'id': 'nested', 'name': 'Nested', 'kind': 'expense', 'parent_id': 'food', 'is_archived': 0},
    ]);
    for (final parentId in ['missing', 'archived', 'income', 'nested']) {
      await expectLater(
        CategoryRepository(profile, db).create(CategoryRecord(
          id: 'child-$parentId', name: 'Child $parentId',
          kind: 'expense', parentId: parentId)),
        throwsA(isA<StateError>()),
      );
    }
    expect(db.inserted, isEmpty);
  });
}
