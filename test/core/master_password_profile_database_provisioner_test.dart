import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/master_password_profile_database_provisioner.dart';
import 'package:my_money_manager/core/database/profile_database.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/core/security/profile_key_envelope_service.dart';

void main() {
  test('creates and opens database using wrapped key, not raw key storage',
      () async {
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    final db = _MemoryDatabaseFactory();
    final provisioner = MasterPasswordProfileDatabaseProvisioner(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: db,
    );
    final id = ProfileId('profile-test');

    expect(await provisioner.hasRecoverableDatabaseKey(id), isFalse);
    final created = await provisioner.create(
      profileId: id,
      verifiedMasterPassword: 'correct horse battery',
    );
    expect(created.ownerProfileId, id);
    expect(db.lastKeyBuffer, isNotNull);
    expect(db.lastKeyBuffer, everyElement(0));
    expect(await envelopes.contains(id), isTrue);
    expect(await provisioner.hasRecoverableDatabaseKey(id), isTrue);

    await created.close();
    final opened = await provisioner.open(
      profileId: id,
      masterPassword: 'correct horse battery',
    );
    expect(opened.ownerProfileId, id);
    expect(db.lastKeyBuffer, everyElement(0));
  });

  test(
      'envelope write failure never deletes database not created by this attempt',
      () async {
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery');
    final envelopeStore = _MemoryEnvelopeStore()..failWrite = true;
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    final db = _MemoryDatabaseFactory();
    final id = ProfileId('preexisting-database');
    db.keys[id.value] = List<int>.filled(32, 0x33);
    final provisioner = MasterPasswordProfileDatabaseProvisioner(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: db,
    );

    await expectLater(
      provisioner.create(
        profileId: id,
        verifiedMasterPassword: 'correct horse battery',
      ),
      throwsStateError,
    );

    expect(db.deleteCalls, 0);
    expect(db.keys[id.value], List<int>.filled(32, 0x33));
    expect(await envelopes.contains(id), isFalse);
    expect(db.lastKeyBuffer, everyElement(0));
  });

  test(
      'failed database open removes the newly created database and wrapped key',
      () async {
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    final db = _MemoryDatabaseFactory()..failOpen = true;
    final provisioner = MasterPasswordProfileDatabaseProvisioner(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: db,
    );
    final id = ProfileId('profile-open-failure');

    await expectLater(
      provisioner.create(
        profileId: id,
        verifiedMasterPassword: 'correct horse battery',
      ),
      throwsStateError,
    );

    expect(db.keys.containsKey(id.value), isFalse);
    expect(db.lastKeyBuffer, everyElement(0));
    expect(await provisioner.hasRecoverableDatabaseKey(id), isFalse);
  });

  test(
      'ownership mismatch closes returned handle before deleting profile material',
      () async {
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    final db = _MemoryDatabaseFactory()
      ..ownerOverride = ProfileId('unexpected-owner');
    final provisioner = MasterPasswordProfileDatabaseProvisioner(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: db,
    );
    final id = ProfileId('profile-owner-mismatch');

    await expectLater(
      provisioner.create(
        profileId: id,
        verifiedMasterPassword: 'correct horse battery',
      ),
      throwsStateError,
    );

    expect(db.lastHandle, isNotNull);
    expect(db.lastHandle!.closed, isTrue);
    expect(db.keys.containsKey(id.value), isFalse);
    expect(await envelopes.contains(id), isFalse);
  });

  test(
      'failed invalid-handle close preserves database and wrapped key for recovery',
      () async {
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    final db = _MemoryDatabaseFactory()
      ..ownerOverride = ProfileId('unexpected-owner')
      ..failHandleClose = true;
    final provisioner = MasterPasswordProfileDatabaseProvisioner(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: db,
    );
    final id = ProfileId('profile-owner-close-failure');

    await expectLater(
      provisioner.create(
        profileId: id,
        verifiedMasterPassword: 'correct horse battery',
      ),
      throwsStateError,
    );

    expect(db.lastHandle, isNotNull);
    expect(db.lastHandle!.closed, isFalse);
    expect(db.keys.containsKey(id.value), isTrue);
    expect(await envelopes.contains(id), isTrue);
    expect(db.lastKeyBuffer, everyElement(0));
  });

  test(
      'failed cleanup preserves wrapped key so registry can retain recoverable profile',
      () async {
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery');
    final envelopeStore = _MemoryEnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    final db = _MemoryDatabaseFactory()
      ..failOpen = true
      ..failDelete = true;
    final provisioner = MasterPasswordProfileDatabaseProvisioner(
      credentials: credentials,
      envelopes: envelopes,
      databaseFactory: db,
    );
    final id = ProfileId('profile-cleanup-failure');

    await expectLater(
      provisioner.create(
        profileId: id,
        verifiedMasterPassword: 'correct horse battery',
      ),
      throwsStateError,
    );

    expect(db.keys.containsKey(id.value), isTrue);
    expect(db.lastKeyBuffer, everyElement(0));
    expect(await provisioner.hasRecoverableDatabaseKey(id), isTrue);

    // The retained registry/envelope/database are a recovery path, not a
    // terminal orphan. Once the transient open failure clears, normal profile
    // selection must be able to reopen the same encrypted database.
    db.failOpen = false;
    db.failDelete = false;
    final recovered = await provisioner.open(
      profileId: id,
      masterPassword: 'correct horse battery',
    );
    expect(recovered.ownerProfileId, id);
    expect(await provisioner.hasRecoverableDatabaseKey(id), isTrue);
  });

  test('rejects wrong master password before database access', () async {
    final credentialStore = _MemoryCredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery');
    final db = _MemoryDatabaseFactory();
    final provisioner = MasterPasswordProfileDatabaseProvisioner(
      credentials: credentials,
      envelopes: ProfileKeyEnvelopeService(
        credentialStore: credentialStore,
        envelopeStore: _MemoryEnvelopeStore(),
      ),
      databaseFactory: db,
    );
    await expectLater(
      provisioner.open(profileId: ProfileId('p'), masterPassword: 'incorrect'),
      throwsStateError,
    );
    expect(db.openCalls, 0);
  });
}

class _MemoryCredentialStore implements MasterCredentialStore {
  String? record;
  @override
  Future<String?> readRecord() async => record;
  @override
  Future<void> writeRecord(String value) async => record = value;
  @override
  Future<void> deleteRecord() async => record = null;
}

class _MemoryEnvelopeStore implements ProfileKeyEnvelopeStore {
  final Map<String, String> records = {};
  bool failWrite = false;
  @override
  Future<bool> contains(ProfileId id) async => records.containsKey(id.value);
  @override
  Future<void> delete(ProfileId id) async => records.remove(id.value);
  @override
  Future<String?> read(ProfileId id) async => records[id.value];
  @override
  Future<void> write(ProfileId id, String value) async {
    if (failWrite) throw StateError('Injected envelope write failure.');
    records[id.value] = value;
  }
}

class _MemoryDatabaseFactory implements ProfileDatabaseFactory {
  final Map<String, List<int>> keys = {};
  int openCalls = 0;
  int deleteCalls = 0;
  bool failOpen = false;
  bool failDelete = false;
  bool failHandleClose = false;
  ProfileId? ownerOverride;
  _MemoryHandle? lastHandle;
  List<int>? lastKeyBuffer;
  @override
  Future<void> createEmpty(ProfileId id, List<int> key) async {
    lastKeyBuffer = key;
    keys[id.value] = List.of(key);
  }

  @override
  Future<void> delete(ProfileId id) async {
    deleteCalls++;
    if (failDelete) throw StateError('Injected database deletion failure.');
    keys.remove(id.value);
  }

  @override
  Future<ProfileDatabaseHandle> open(ProfileId id, List<int> key) async {
    lastKeyBuffer = key;
    openCalls++;
    if (failOpen) throw StateError('Injected database open failure.');
    final expected = keys[id.value];
    if (expected == null || base64Encode(expected) != base64Encode(key)) {
      throw StateError('Database key mismatch.');
    }
    final handle = _MemoryHandle(ownerOverride ?? id)
      ..failClose = failHandleClose;
    lastHandle = handle;
    return handle;
  }
}

class _MemoryHandle implements ProfileDatabaseHandle {
  _MemoryHandle(this.ownerProfileId);
  @override
  final ProfileId ownerProfileId;
  bool closed = false;
  bool failClose = false;
  @override
  Future<void> close() async {
    if (failClose) throw StateError('Injected native handle close failure.');
    closed = true;
  }
  @override
  Future<void> verifyIntegrity() async {}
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
