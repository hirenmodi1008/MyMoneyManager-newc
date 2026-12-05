import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/profile_database.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/profiles/profile_registry.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/core/security/profile_database_key_verifier.dart';
import 'package:my_money_manager/core/security/profile_key_envelope_service.dart';
import 'package:my_money_manager/features/profiles/domain/profile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('verifies envelope key by opening and checking its profile database',
      () async {
    final profile = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Personal',
      createdAt: DateTime.utc(2026),
    );
    final registry = ProfileRegistry(_RegistryStore([profile]));
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    final expectedKey = List<int>.generate(32, (index) => index);
    await envelopes.wrapDatabaseKey(
      profileId: ProfileId(profile.id),
      databaseKey: expectedKey,
      verifiedMasterPassword: 'correct horse battery staple',
    );
    final factory = _FakeDatabaseFactory(expectedKey);
    final verifier = ProfileDatabaseKeyVerifier(
      registry: registry,
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
    );

    expect(result.verified, 1);
    expect(result.failed, 0);
    expect(factory.openCount, 1);
    expect(factory.lastHandle.closed, isTrue);
    expect(factory.openedKeyBuffer, everyElement(0),
        reason: 'Verifier must clear its temporary key buffer.');
  });

  test('reports envelope keys that have no registry profile record', () async {
    final profile = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Personal',
      createdAt: DateTime.utc(2026),
    );
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    final profileKey = List<int>.filled(32, 7);
    final orphanId = ProfileId.generate();
    await envelopes.wrapDatabaseKey(
      profileId: orphanId,
      databaseKey: profileKey,
      verifiedMasterPassword: 'correct horse battery staple',
    );
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([profile])),
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: _FakeDatabaseFactory(List<int>.filled(32, 1)),
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
    );

    expect(result.orphanedEnvelope, 1);
    final orphanItem = result.items.singleWhere(
      (item) =>
          item.status == ProfileDatabaseVerificationStatus.orphanedEnvelope,
    );
    expect(orphanItem.profileId, orphanId.value);
    expect(orphanItem.error, contains('not opened, changed, or deleted'));
  });

  test('reports a registered profile with no key envelope', () async {
    final profile = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Personal',
      createdAt: DateTime.utc(2026),
    );
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final factory = _FakeDatabaseFactory(List<int>.filled(32, 1));
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([profile])),
      credentials: credentials,
      envelopes: ProfileKeyEnvelopeService(
        credentialStore: credentialStore,
        envelopeStore: _MemoryEnvelopeStore(),
      ),
      databaseFactory: factory,
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
    );

    expect(result.missingEnvelope, 1);
    expect(result.failed, 0);
    expect(result.items.single.status,
        ProfileDatabaseVerificationStatus.missingEnvelope);
    expect(factory.openCount, 0);
  });

  test('reports a corrupted envelope without opening a database', () async {
    final profile = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Personal',
      createdAt: DateTime.utc(2026),
    );
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final envelopeStore = _MemoryEnvelopeStore();
    envelopeStore.values[profile.id] = 'corrupted-envelope';
    final factory = _FakeDatabaseFactory(List<int>.filled(32, 1));
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([profile])),
      credentials: credentials,
      envelopes: ProfileKeyEnvelopeService(
        credentialStore: credentialStore,
        envelopeStore: envelopeStore,
      ),
      databaseFactory: factory,
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
    );

    expect(result.failed, 1);
    expect(
        result.items.single.status, ProfileDatabaseVerificationStatus.failed);
    expect(factory.openCount, 0);
  });

  test('rejects an envelope copied to a different profile id', () async {
    final profile = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Personal',
      createdAt: DateTime.utc(2026),
    );
    final originalId = ProfileId.generate();
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    await envelopes.wrapDatabaseKey(
      profileId: originalId,
      databaseKey: List<int>.filled(32, 9),
      verifiedMasterPassword: 'correct horse battery staple',
    );
    envelopeStore.values[profile.id] =
        envelopeStore.values.remove(originalId.value)!;
    final factory = _FakeDatabaseFactory(List<int>.filled(32, 9));
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([profile])),
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
    );

    expect(result.failed, 1);
    expect(factory.openCount, 0);
  });

  test('reports SQLCipher open failure and clears the temporary key buffer',
      () async {
    final profile = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Personal',
      createdAt: DateTime.utc(2026),
    );
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    await envelopes.wrapDatabaseKey(
      profileId: ProfileId(profile.id),
      databaseKey: List<int>.filled(32, 3),
      verifiedMasterPassword: 'correct horse battery staple',
    );
    final factory = _FakeDatabaseFactory(List<int>.filled(32, 3))
      ..failOpen = true;
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([profile])),
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
    );

    expect(result.failed, 1);
    expect(factory.openCount, 1);
    expect(factory.openedKeyBuffer, everyElement(0));
  });

  test('closes database after integrity failure and reports failure', () async {
    final profile = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Personal',
      createdAt: DateTime.utc(2026),
    );
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    await envelopes.wrapDatabaseKey(
      profileId: ProfileId(profile.id),
      databaseKey: List<int>.filled(32, 4),
      verifiedMasterPassword: 'correct horse battery staple',
    );
    final factory = _FakeDatabaseFactory(List<int>.filled(32, 4))
      ..failIntegrity = true;
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([profile])),
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
    );

    expect(result.failed, 1);
    expect(factory.lastHandle.closed, isTrue);
  });

  test('rejects a database handle owned by a different profile', () async {
    final profile = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Personal',
      createdAt: DateTime.utc(2026),
    );
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    await envelopes.wrapDatabaseKey(
      profileId: ProfileId(profile.id),
      databaseKey: List<int>.filled(32, 5),
      verifiedMasterPassword: 'correct horse battery staple',
    );
    final factory = _FakeDatabaseFactory(List<int>.filled(32, 5))
      ..returnedOwner = ProfileId.generate();
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([profile])),
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
    );

    expect(result.failed, 1);
    expect(factory.lastHandle.closed, isTrue);
  });

  test('treats database close failure as verification failure', () async {
    final profile = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Personal',
      createdAt: DateTime.utc(2026),
    );
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    await envelopes.wrapDatabaseKey(
      profileId: ProfileId(profile.id),
      databaseKey: List<int>.filled(32, 6),
      verifiedMasterPassword: 'correct horse battery staple',
    );
    final factory = _FakeDatabaseFactory(List<int>.filled(32, 6))
      ..failClose = true;
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([profile])),
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
    );

    expect(result.verified, 0);
    expect(result.failed, 1);
    expect(result.items.single.error, contains('Database close failed'));
  });

  test('excludes archived profiles when requested', () async {
    final active = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Active',
      createdAt: DateTime.utc(2026),
    );
    final archived = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Archived',
      createdAt: DateTime.utc(2026),
      isArchived: true,
    );
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    for (final profile in [active, archived]) {
      await envelopes.wrapDatabaseKey(
        profileId: ProfileId(profile.id),
        databaseKey: List<int>.filled(32, profile == active ? 7 : 8),
        verifiedMasterPassword: 'correct horse battery staple',
      );
    }
    final factory = _FakeDatabaseFactory(List<int>.filled(32, 7));
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([active, archived])),
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
      includeArchived: false,
    );

    expect(result.items.map((item) => item.profileName), ['Active']);
    expect(factory.openCount, 1);
  });

  test('continues verifying remaining profiles after one profile fails',
      () async {
    final first = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'First',
      createdAt: DateTime.utc(2026),
    );
    final second = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Second',
      createdAt: DateTime.utc(2026),
    );
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    await envelopes.wrapDatabaseKey(
      profileId: ProfileId(first.id),
      databaseKey: List<int>.filled(32, 1),
      verifiedMasterPassword: 'correct horse battery staple',
    );
    await envelopes.wrapDatabaseKey(
      profileId: ProfileId(second.id),
      databaseKey: List<int>.filled(32, 2),
      verifiedMasterPassword: 'correct horse battery staple',
    );
    final factory = _FakeDatabaseFactory(List<int>.filled(32, 1));
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([first, second])),
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: factory,
    );

    final result = await verifier.verifyAll(
      masterPassword: 'correct horse battery staple',
    );

    expect(result.verified, 1);
    expect(result.failed, 1);
    expect(result.items.map((item) => item.status), [
      ProfileDatabaseVerificationStatus.verified,
      ProfileDatabaseVerificationStatus.failed,
    ]);
    expect(factory.openCount, 2);
  });

  test('wrong master password aborts before opening any database', () async {
    final profile = FinanceProfile(
      id: ProfileId.generate().value,
      name: 'Personal',
      createdAt: DateTime.utc(2026),
    );
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery staple');
    final factory = _FakeDatabaseFactory(List<int>.filled(32, 1));
    final verifier = ProfileDatabaseKeyVerifier(
      registry: ProfileRegistry(_RegistryStore([profile])),
      credentials: credentials,
      envelopes: ProfileKeyEnvelopeService(
        credentialStore: credentialStore,
        envelopeStore: _MemoryEnvelopeStore(),
      ),
      databaseFactory: factory,
    );

    await expectLater(
      verifier.verifyAll(masterPassword: 'wrong password'),
      throwsA(isA<StateError>()),
    );
    expect(factory.openCount, 0);
  });
}

class _RegistryStore implements ProfileRegistryStore {
  _RegistryStore(this.profiles);
  final List<FinanceProfile> profiles;
  @override
  Future<List<FinanceProfile>> readAll() async => profiles;
  @override
  Future<void> writeAll(List<FinanceProfile> profiles) async {}
}

class _MemoryCredentialStore implements MasterCredentialStore {
  String? record;
  @override
  Future<String?> readRecord() async => record;
  @override
  Future<void> writeRecord(String value) async {
    record = value;
  }

  @override
  Future<void> deleteRecord() async {
    record = null;
  }
}

class _MemoryEnvelopeStore
    implements ProfileKeyEnvelopeStore, ProfileKeyEnvelopeInventory {
  final Map<String, String> values = {};
  @override
  Future<bool> contains(ProfileId id) async => values.containsKey(id.value);
  @override
  Future<void> delete(ProfileId id) async {
    values.remove(id.value);
  }

  @override
  Future<String?> read(ProfileId id) async => values[id.value];
  @override
  Future<void> write(ProfileId id, String envelope) async {
    values[id.value] = envelope;
  }

  @override
  Future<Set<ProfileId>> listProfileIdsWithEnvelopes() async =>
      values.keys.map(ProfileId.new).toSet();
}

class _FakeDatabaseFactory implements ProfileDatabaseFactory {
  _FakeDatabaseFactory(this.expectedKey);
  final List<int> expectedKey;
  int openCount = 0;
  late _FakeHandle lastHandle;
  List<int>? openedKeyBuffer;
  bool failOpen = false;
  bool failIntegrity = false;
  bool failClose = false;
  ProfileId? returnedOwner;

  @override
  Future<ProfileDatabaseHandle> open(ProfileId id, List<int> key) async {
    openCount++;
    openedKeyBuffer = key;
    if (failOpen || !_same(key, expectedKey)) {
      throw StateError('SQLCipher key rejected');
    }
    lastHandle = _FakeHandle(
      returnedOwner ?? id,
      failIntegrity: failIntegrity,
      failClose: failClose,
    );
    return lastHandle;
  }

  @override
  Future<void> createEmpty(ProfileId id, List<int> key) async {}
  @override
  Future<void> delete(ProfileId id) async {}

  bool _same(List<int> a, List<int> b) =>
      a.length == b.length &&
      List.generate(a.length, (i) => a[i] == b[i]).every((v) => v);
}

class _FakeHandle implements ProfileDatabaseHandle {
  _FakeHandle(
    this.ownerProfileId, {
    this.failIntegrity = false,
    this.failClose = false,
  });
  @override
  final ProfileId ownerProfileId;
  final bool failIntegrity;
  final bool failClose;
  bool closed = false;
  @override
  Future<void> close() async {
    closed = true;
    if (failClose) throw StateError('Injected database close failure');
  }

  @override
  Future<void> verifyIntegrity() async {
    if (failIntegrity) throw StateError('Injected SQLCipher integrity failure');
  }

  @override
  Future<int> insert(String table, Map<String, Object?> values) async => 1;
  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) async =>
      [];
  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) async =>
      0;
  @override
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) async =>
      0;
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {}
  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) async =>
      [];
  @override
  Future<T> transaction<T>(
          Future<T> Function(ProfileDatabaseHandle txn) action) =>
      action(this);
}
