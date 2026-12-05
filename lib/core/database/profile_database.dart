import '../profiles/profile_id.dart';

/// Every opened database handle is tagged with the profile that owns it.
/// Repositories must compare this id with the active profile before each use.
abstract interface class ProfileDatabaseHandle {
  ProfileId get ownerProfileId;
  Future<void> close();
  Future<void> verifyIntegrity();
  Future<int> insert(String table, Map<String, Object?> values);
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  });
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  });
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  });
  Future<void> execute(String sql, [List<Object?>? arguments]);
  Future<List<Map<String, Object?>>> rawQuery(String sql,
      [List<Object?>? arguments]);
  Future<T> transaction<T>(
      Future<T> Function(ProfileDatabaseHandle txn) action);
}

abstract interface class ProfileDatabaseFactory {
  Future<ProfileDatabaseHandle> open(
      ProfileId profileId, List<int> databaseKey);
  Future<void> createEmpty(ProfileId profileId, List<int> databaseKey);
  Future<void> delete(ProfileId profileId);
}

void assertProfileOwnership(
    {required ProfileId requested, required ProfileDatabaseHandle handle}) {
  if (requested != handle.ownerProfileId) {
    throw StateError(
        'Database/profile mismatch. Refusing cross-profile access.');
  }
}
