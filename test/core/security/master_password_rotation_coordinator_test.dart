import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/profiles/profile_registry.dart';
import 'package:my_money_manager/core/security/master_password_rotation_coordinator.dart';
import 'package:my_money_manager/core/security/master_password_rotation_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/core/security/profile_key_envelope_service.dart';
import 'package:my_money_manager/features/profiles/domain/profile.dart';

class _RegistryStore implements ProfileRegistryStore {
  _RegistryStore(this.profiles);
  List<FinanceProfile> profiles;
  @override
  Future<List<FinanceProfile>> readAll() async => profiles;
  @override
  Future<void> writeAll(List<FinanceProfile> value) async {
    profiles = value;
  }
}

class _CredentialStore implements MasterCredentialStore {
  String? value;
  @override
  Future<String?> readRecord() async => value;
  @override
  Future<void> writeRecord(String record) async {
    value = record;
  }

  @override
  Future<void> deleteRecord() async {
    value = null;
  }
}

class _EnvelopeStore
    implements ProfileKeyEnvelopeStore, ProfileKeyEnvelopeInventory {
  final Map<String, String> values = {};
  @override
  Future<String?> read(ProfileId id) async => values[id.value];
  @override
  Future<void> write(ProfileId id, String envelope) async {
    values[id.value] = envelope;
  }

  @override
  Future<void> delete(ProfileId id) async {
    values.remove(id.value);
  }

  @override
  Future<bool> contains(ProfileId id) async => values.containsKey(id.value);
  @override
  Future<Set<ProfileId>> listProfileIdsWithEnvelopes() async =>
      values.keys.map((value) => ProfileId(value)).toSet();
}

class _JournalStore implements MasterPasswordRotationJournalStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String encoded) async {
    value = encoded;
  }

  @override
  Future<void> delete() async {
    value = null;
  }
}

void main() {
  test(
      'rotation inventory includes active and archived profiles with envelopes only',
      () async {
    final now = DateTime.utc(2026);
    final registry = ProfileRegistry(_RegistryStore([
      FinanceProfile(id: 'active-with-key', name: 'Active', createdAt: now),
      FinanceProfile(
          id: 'archived-with-key',
          name: 'Archived',
          createdAt: now,
          isArchived: true),
      FinanceProfile(
          id: 'profile-without-key', name: 'Incomplete', createdAt: now),
    ]));
    final credentials = _CredentialStore();
    final envelopeStore = _EnvelopeStore();
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentials,
      envelopeStore: envelopeStore,
    );
    envelopeStore.values['active-with-key'] = 'test-envelope';
    envelopeStore.values['archived-with-key'] = 'test-envelope';
    final coordinator = MasterPasswordRotationCoordinator(
      registry: registry,
      envelopes: envelopes,
      rotation: MasterPasswordRotationService(
        credentialStore: credentials,
        envelopeStore: envelopeStore,
        journalStore: _JournalStore(),
      ),
    );

    final ids = await coordinator.listProfilesWithDatabaseKeys();
    expect(ids.map((id) => id.value).toSet(), {
      'active-with-key',
      'archived-with-key',
    });
    expect(ids, hasLength(2));
  });

  test('security inventory audit identifies missing and orphaned envelopes',
      () async {
    final now = DateTime.utc(2026);
    final registry = ProfileRegistry(_RegistryStore([
      FinanceProfile(id: 'registered-key', name: 'Has key', createdAt: now),
      FinanceProfile(
          id: 'registered-missing', name: 'Missing key', createdAt: now),
      FinanceProfile(
          id: 'archived-key',
          name: 'Archived key',
          createdAt: now,
          isArchived: true),
    ]));
    final credentials = _CredentialStore();
    final envelopeStore = _EnvelopeStore();
    envelopeStore.values['registered-key'] = 'wrapped';
    envelopeStore.values['archived-key'] = 'wrapped';
    envelopeStore.values['orphan-envelope'] = 'wrapped';
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentials,
      envelopeStore: envelopeStore,
    );
    final coordinator = MasterPasswordRotationCoordinator(
      registry: registry,
      envelopes: envelopes,
      rotation: MasterPasswordRotationService(
        credentialStore: credentials,
        envelopeStore: envelopeStore,
        journalStore: _JournalStore(),
      ),
      inventory: envelopeStore,
    );

    final audit = await coordinator.auditKeyInventory();
    expect(audit.isConsistent, isFalse);
    expect(audit.profilesMissingEnvelopes.map((id) => id.value),
        {'registered-missing'});
    expect(audit.orphanedEnvelopes.map((id) => id.value), {'orphan-envelope'});
    expect(audit.registryProfileIds, hasLength(3));
    expect(audit.envelopeProfileIds, hasLength(3));
  });

  test('master password rotation is blocked when orphaned envelopes exist',
      () async {
    final now = DateTime.utc(2026);
    final registry = ProfileRegistry(_RegistryStore([
      FinanceProfile(id: 'known-profile', name: 'Known', createdAt: now),
    ]));
    final credentials = _CredentialStore();
    final envelopeStore = _EnvelopeStore();
    envelopeStore.values['known-profile'] = 'wrapped';
    envelopeStore.values['orphan-envelope'] = 'wrapped';
    final envelopes = ProfileKeyEnvelopeService(
      credentialStore: credentials,
      envelopeStore: envelopeStore,
    );
    final coordinator = MasterPasswordRotationCoordinator(
      registry: registry,
      envelopes: envelopes,
      rotation: MasterPasswordRotationService(
        credentialStore: credentials,
        envelopeStore: envelopeStore,
        journalStore: _JournalStore(),
      ),
      inventory: envelopeStore,
    );

    await expectLater(
      coordinator.rotate(
        currentPassword: 'current-password',
        newPassword: 'new-password-123',
      ),
      throwsA(isA<StateError>().having(
        (error) => error.message,
        'message',
        contains('Orphaned wrapped profile keys'),
      )),
    );
  });
}
