import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/profile_database_key_installation_service.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/profiles/profile_registry.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/core/security/profile_key_envelope_service.dart';
import 'package:my_money_manager/features/profiles/domain/profile.dart';

class _MemoryCredentialStore implements MasterCredentialStore {
  String? value;
  @override
  Future<String?> readRecord() async => value;
  @override
  Future<void> writeRecord(String record) async => value = record;
  @override
  Future<void> deleteRecord() async => value = null;
}

class _MemoryEnvelopeStore implements ProfileKeyEnvelopeStore {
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

class _MemoryRegistryStore implements ProfileRegistryStore {
  _MemoryRegistryStore(this.profiles);
  List<FinanceProfile> profiles;
  @override
  Future<List<FinanceProfile>> readAll() async => List.of(profiles);
  @override
  Future<void> writeAll(List<FinanceProfile> value) async =>
      profiles = List.of(value);
}

void main() {
  const password = 'shared master password';
  const profileId = 'new-device-profile';
  late ProfileKeyEnvelopeService source;
  late ProfileKeyEnvelopeService destination;
  late _MemoryEnvelopeStore destinationEnvelopeStore;
  late ProfileRegistry registry;
  late ProfileDatabaseKeyInstallationService installer;
  final expectedDatabaseKey =
      List<int>.generate(32, (index) => (index * 9 + 17) % 256);

  setUp(() async {
    final sourceCredentials = _MemoryCredentialStore();
    await MasterCredentialService(store: sourceCredentials)
        .setMasterPassword(password);
    source = ProfileKeyEnvelopeService(
      credentialStore: sourceCredentials,
      envelopeStore: _MemoryEnvelopeStore(),
    );
    await source.wrapDatabaseKey(
      profileId: ProfileId(profileId),
      databaseKey: expectedDatabaseKey,
      verifiedMasterPassword: password,
    );

    final destinationCredentials = _MemoryCredentialStore();
    await MasterCredentialService(store: destinationCredentials)
        .setMasterPassword(password);
    destinationEnvelopeStore = _MemoryEnvelopeStore();
    destination = ProfileKeyEnvelopeService(
      credentialStore: destinationCredentials,
      envelopeStore: destinationEnvelopeStore,
    );
    registry = ProfileRegistry(_MemoryRegistryStore([
      FinanceProfile(
        id: profileId,
        name: 'Personal',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]));
    installer = ProfileDatabaseKeyInstallationService(
      registry: registry,
      keyEnvelopes: destination,
    );
  });

  test('installs portable database key for an existing registry profile',
      () async {
    final portable = await source.exportPortableDatabaseKeyEnvelope(
      profileId: ProfileId(profileId),
      verifiedMasterPassword: password,
    );

    await installer.installPortableKey(
      profileId: ProfileId(profileId),
      portableEnvelope: portable,
      verifiedMasterPassword: password,
    );

    expect(
      await destinationEnvelopeStore.contains(ProfileId(profileId)),
      isTrue,
    );
    expect(
      await destination.unwrapDatabaseKey(
        profileId: ProfileId(profileId),
        verifiedMasterPassword: password,
      ),
      expectedDatabaseKey,
    );
  });

  test('rejects unknown profile before writing a local database key',
      () async {
    final portable = await source.exportPortableDatabaseKeyEnvelope(
      profileId: ProfileId(profileId),
      verifiedMasterPassword: password,
    );

    await expectLater(
      installer.installPortableKey(
        profileId: ProfileId('not-in-registry'),
        portableEnvelope: portable,
        verifiedMasterPassword: password,
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      await destinationEnvelopeStore.contains(ProfileId('not-in-registry')),
      isFalse,
    );
  });

  test('wrong password does not install local database key', () async {
    final portable = await source.exportPortableDatabaseKeyEnvelope(
      profileId: ProfileId(profileId),
      verifiedMasterPassword: password,
    );

    await expectLater(
      installer.installPortableKey(
        profileId: ProfileId(profileId),
        portableEnvelope: portable,
        verifiedMasterPassword: 'incorrect password',
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      await destinationEnvelopeStore.contains(ProfileId(profileId)),
      isFalse,
    );
  });

  test('does not overwrite a destination profile database key', () async {
    final portable = await source.exportPortableDatabaseKeyEnvelope(
      profileId: ProfileId(profileId),
      verifiedMasterPassword: password,
    );
    final originalKey = List<int>.filled(32, 88);
    await destination.wrapDatabaseKey(
      profileId: ProfileId(profileId),
      databaseKey: originalKey,
      verifiedMasterPassword: password,
    );
    final originalEnvelope =
        await destinationEnvelopeStore.read(ProfileId(profileId));

    await expectLater(
      installer.installPortableKey(
        profileId: ProfileId(profileId),
        portableEnvelope: portable,
        verifiedMasterPassword: password,
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      await destinationEnvelopeStore.read(ProfileId(profileId)),
      originalEnvelope,
    );
    expect(
      await destination.unwrapDatabaseKey(
        profileId: ProfileId(profileId),
        verifiedMasterPassword: password,
      ),
      originalKey,
    );
  });
}
