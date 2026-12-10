import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/core/security/profile_key_envelope_service.dart';

class MemoryCredentialStore implements MasterCredentialStore {
  String? value;
  @override
  Future<String?> readRecord() async => value;
  @override
  Future<void> writeRecord(String record) async => value = record;
  @override
  Future<void> deleteRecord() async => value = null;
}

class MemoryEnvelopeStore implements ProfileKeyEnvelopeStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(ProfileId id) async => values[id.value];
  @override
  Future<void> write(ProfileId id, String envelope) async =>
      values[id.value] = envelope;
  @override
  Future<void> delete(ProfileId id) async => values.remove(id.value);
  @override
  Future<bool> contains(ProfileId id) async => values.containsKey(id.value);
}

void main() {
  test('wraps and unwraps a profile key with the configured password',
      () async {
    final credentials = MemoryCredentialStore();
    final credentialService = MasterCredentialService(store: credentials);
    await credentialService.setMasterPassword('correct horse battery');
    final envelopes = MemoryEnvelopeStore();
    final service = ProfileKeyEnvelopeService(
      credentialStore: credentials,
      envelopeStore: envelopes,
    );
    final id = ProfileId('profile-a');
    final key = List<int>.generate(32, (i) => i);
    await service.wrapDatabaseKey(
      profileId: id,
      databaseKey: key,
      verifiedMasterPassword: 'correct horse battery',
    );
    final unwrapped = await service.unwrapDatabaseKey(
      profileId: id,
      verifiedMasterPassword: 'correct horse battery',
    );
    expect(unwrapped, key);
    expect(() => unwrapped.fillRange(0, unwrapped.length, 0), returnsNormally);
    expect(unwrapped, everyElement(0));
  });

  test(
      'portable database envelope opens with same password and different local salt',
      () async {
    final sourceCredentials = MemoryCredentialStore();
    await MasterCredentialService(store: sourceCredentials)
        .setMasterPassword('shared master password');
    final sourceStore = MemoryEnvelopeStore();
    final source = ProfileKeyEnvelopeService(
      credentialStore: sourceCredentials,
      envelopeStore: sourceStore,
    );
    final id = ProfileId('portable-profile');
    final expectedKey = List<int>.generate(32, (index) => 255 - index);
    await source.wrapDatabaseKey(
      profileId: id,
      databaseKey: expectedKey,
      verifiedMasterPassword: 'shared master password',
    );
    final portable = await source.exportPortableDatabaseKeyEnvelope(
      profileId: id,
      verifiedMasterPassword: 'shared master password',
    );

    final destinationCredentials = MemoryCredentialStore();
    await MasterCredentialService(store: destinationCredentials)
        .setMasterPassword('shared master password');
    final destination = ProfileKeyEnvelopeService(
      credentialStore: destinationCredentials,
      envelopeStore: MemoryEnvelopeStore(),
    );
    final opened = await destination.unwrapPortableDatabaseKeyEnvelope(
      profileId: id,
      envelope: portable,
      verifiedMasterPassword: 'shared master password',
    );
    expect(opened, expectedKey);
  });

  test(
      'portable database envelope rejects wrong password and profile substitution',
      () async {
    final credentials = MemoryCredentialStore();
    await MasterCredentialService(store: credentials)
        .setMasterPassword('shared master password');
    final store = MemoryEnvelopeStore();
    final service = ProfileKeyEnvelopeService(
      credentialStore: credentials,
      envelopeStore: store,
    );
    final id = ProfileId('portable-profile');
    await service.wrapDatabaseKey(
      profileId: id,
      databaseKey: List<int>.filled(32, 19),
      verifiedMasterPassword: 'shared master password',
    );
    final portable = await service.exportPortableDatabaseKeyEnvelope(
      profileId: id,
      verifiedMasterPassword: 'shared master password',
    );
    await expectLater(
      service.unwrapPortableDatabaseKeyEnvelope(
        profileId: id,
        envelope: portable,
        verifiedMasterPassword: 'wrong password',
      ),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      service.unwrapPortableDatabaseKeyEnvelope(
        profileId: ProfileId('another-profile'),
        envelope: portable,
        verifiedMasterPassword: 'shared master password',
      ),
      throwsA(anything),
    );
  });

  test('imports portable database envelope into destination local store',
      () async {
    const password = 'shared master password';
    final sourceCredentials = MemoryCredentialStore();
    await MasterCredentialService(store: sourceCredentials)
        .setMasterPassword(password);
    final sourceStore = MemoryEnvelopeStore();
    final source = ProfileKeyEnvelopeService(
      credentialStore: sourceCredentials,
      envelopeStore: sourceStore,
    );
    final id = ProfileId('cross-device-profile');
    final expectedKey = List<int>.generate(32, (i) => i + 11);
    await source.wrapDatabaseKey(
      profileId: id,
      databaseKey: expectedKey,
      verifiedMasterPassword: password,
    );
    final portable = await source.exportPortableDatabaseKeyEnvelope(
      profileId: id,
      verifiedMasterPassword: password,
    );

    final destinationCredentials = MemoryCredentialStore();
    await MasterCredentialService(store: destinationCredentials)
        .setMasterPassword(password);
    final destinationStore = MemoryEnvelopeStore();
    final destination = ProfileKeyEnvelopeService(
      credentialStore: destinationCredentials,
      envelopeStore: destinationStore,
    );
    await destination.importPortableDatabaseKeyEnvelope(
      profileId: id,
      envelope: portable,
      verifiedMasterPassword: password,
    );

    expect(await destinationStore.contains(id), isTrue);
    expect(
      await destination.unwrapDatabaseKey(
        profileId: id,
        verifiedMasterPassword: password,
      ),
      expectedKey,
    );
  });

  test('portable import refuses to overwrite an existing local envelope',
      () async {
    const password = 'shared master password';
    final credentials = MemoryCredentialStore();
    await MasterCredentialService(store: credentials)
        .setMasterPassword(password);
    final store = MemoryEnvelopeStore();
    final service = ProfileKeyEnvelopeService(
      credentialStore: credentials,
      envelopeStore: store,
    );
    final id = ProfileId('existing-local-profile');
    final originalKey = List<int>.filled(32, 31);
    await service.wrapDatabaseKey(
      profileId: id,
      databaseKey: originalKey,
      verifiedMasterPassword: password,
    );
    final originalEnvelope = await store.read(id);
    final portable = await service.exportPortableDatabaseKeyEnvelope(
      profileId: id,
      verifiedMasterPassword: password,
    );

    await expectLater(
      service.importPortableDatabaseKeyEnvelope(
        profileId: id,
        envelope: portable,
        verifiedMasterPassword: password,
      ),
      throwsA(isA<StateError>()),
    );
    expect(await store.read(id), originalEnvelope);
    expect(
      await service.unwrapDatabaseKey(
        profileId: id,
        verifiedMasterPassword: password,
      ),
      originalKey,
    );
  });

  test('portable import with wrong password does not write a local envelope',
      () async {
    const password = 'shared master password';
    final sourceCredentials = MemoryCredentialStore();
    await MasterCredentialService(store: sourceCredentials)
        .setMasterPassword(password);
    final sourceStore = MemoryEnvelopeStore();
    final source = ProfileKeyEnvelopeService(
      credentialStore: sourceCredentials,
      envelopeStore: sourceStore,
    );
    final id = ProfileId('wrong-password-profile');
    await source.wrapDatabaseKey(
      profileId: id,
      databaseKey: List<int>.filled(32, 44),
      verifiedMasterPassword: password,
    );
    final portable = await source.exportPortableDatabaseKeyEnvelope(
      profileId: id,
      verifiedMasterPassword: password,
    );

    final destinationCredentials = MemoryCredentialStore();
    await MasterCredentialService(store: destinationCredentials)
        .setMasterPassword(password);
    final destinationStore = MemoryEnvelopeStore();
    final destination = ProfileKeyEnvelopeService(
      credentialStore: destinationCredentials,
      envelopeStore: destinationStore,
    );
    await expectLater(
      destination.importPortableDatabaseKeyEnvelope(
        profileId: id,
        envelope: portable,
        verifiedMasterPassword: 'incorrect password',
      ),
      throwsA(isA<StateError>()),
    );
    expect(await destinationStore.contains(id), isFalse);
  });

  test('rejects wrong password and profile substitution', () async {
    final credentials = MemoryCredentialStore();
    await MasterCredentialService(store: credentials)
        .setMasterPassword('correct horse battery');
    final envelopes = MemoryEnvelopeStore();
    final service = ProfileKeyEnvelopeService(
      credentialStore: credentials,
      envelopeStore: envelopes,
    );
    final id = ProfileId('profile-a');
    await service.wrapDatabaseKey(
      profileId: id,
      databaseKey: List<int>.filled(32, 7),
      verifiedMasterPassword: 'correct horse battery',
    );
    await expectLater(
      service.unwrapDatabaseKey(
          profileId: id, verifiedMasterPassword: 'wrong password'),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      service.unwrapDatabaseKey(
          profileId: ProfileId('profile-b'),
          verifiedMasterPassword: 'correct horse battery'),
      throwsA(anything),
    );
  });
}
