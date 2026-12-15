import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/core/security/profile_key_envelope_service.dart';
import 'package:my_money_manager/core/security/profile_key_migrator.dart';
import 'package:my_money_manager/core/security/profile_key_store.dart';

void main() {
  test('migrates key and deletes legacy copy only after envelope verification',
      () async {
    final credentialStore = _CredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery');
    final envelopeStore = _EnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    final legacy = _LegacyKeyStore();
    final id = ProfileId('legacy-profile');
    final originalKey = List<int>.generate(32, (i) => i + 1);
    legacy.values[id.value] = originalKey;

    final result = await ProfileKeyMigrator(
      legacyKeyStore: legacy,
      envelopes: envelopes,
      credentials: credentials,
    ).migrate(profileId: id, masterPassword: 'correct horse battery');

    expect(result, ProfileKeyMigrationResult.migrated);
    expect(legacy.values.containsKey(id.value), isFalse);
    // The legacy store's backing value is not modified by clearing the
    // migrator-owned copy.
    expect(originalKey, List<int>.generate(32, (i) => i + 1));
    expect(
        await envelopes.unwrapDatabaseKey(
          profileId: id,
          verifiedMasterPassword: 'correct horse battery',
        ),
        originalKey);
  });

  test('wrong password leaves legacy key untouched', () async {
    final credentialStore = _CredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery');
    final legacy = _LegacyKeyStore();
    final id = ProfileId('legacy-profile');
    legacy.values[id.value] = List<int>.filled(32, 9);
    final migrator = ProfileKeyMigrator(
      legacyKeyStore: legacy,
      envelopes: ProfileKeyEnvelopeService(
        credentialStore: credentialStore,
        envelopeStore: _EnvelopeStore(),
      ),
      credentials: credentials,
    );

    await expectLater(
      migrator.migrate(profileId: id, masterPassword: 'wrong password'),
      throwsStateError,
    );
    expect(legacy.values.containsKey(id.value), isTrue);
  });

  test('retry completes legacy deletion when envelope already exists',
      () async {
    final credentialStore = _CredentialStore();
    final credentials = MasterCredentialService(store: credentialStore);
    await credentials.setMasterPassword('correct horse battery');
    final envelopeStore = _EnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentialStore,
      envelopeStore: envelopeStore,
    );
    final legacy = _LegacyKeyStore();
    final id = ProfileId('legacy-profile');
    final key = List<int>.filled(32, 3);
    legacy.values[id.value] = key;
    await envelopes.wrapDatabaseKey(
      profileId: id,
      databaseKey: key,
      verifiedMasterPassword: 'correct horse battery',
    );

    final result = await ProfileKeyMigrator(
      legacyKeyStore: legacy,
      envelopes: envelopes,
      credentials: credentials,
    ).migrate(profileId: id, masterPassword: 'correct horse battery');

    expect(result, ProfileKeyMigrationResult.alreadyMigrated);
    expect(legacy.values.containsKey(id.value), isFalse);
  });
}

class _CredentialStore implements MasterCredentialStore {
  String? value;
  @override
  Future<String?> readRecord() async => value;
  @override
  Future<void> writeRecord(String record) async => value = record;
  @override
  Future<void> deleteRecord() async => value = null;
}

class _EnvelopeStore implements ProfileKeyEnvelopeStore {
  final Map<String, String> values = {};
  @override
  Future<bool> contains(ProfileId id) async => values.containsKey(id.value);
  @override
  Future<void> delete(ProfileId id) async => values.remove(id.value);
  @override
  Future<String?> read(ProfileId id) async => values[id.value];
  @override
  Future<void> write(ProfileId id, String envelope) async =>
      values[id.value] = envelope;
}

class _LegacyKeyStore implements ProfileKeyStore {
  final Map<String, List<int>> values = {};
  @override
  Future<bool> containsWrappedKey(ProfileId id) async =>
      values.containsKey(id.value);
  @override
  Future<void> createWrappedKey(ProfileId id) async =>
      throw UnimplementedError();
  @override
  Future<void> deleteWrappedKey(ProfileId id) async => values.remove(id.value);
  @override
  Future<List<int>> unwrapDatabaseKey(ProfileId id) async =>
      List.unmodifiable(values[id.value]!);
}
