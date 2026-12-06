import '../profiles/profile_id.dart';
import '../profiles/profile_registry.dart';
import 'master_password_rotation_service.dart';
import 'profile_key_envelope_service.dart';

/// Compares registry entries with wrapped database-key records.
class ProfileKeyInventoryAudit {
  ProfileKeyInventoryAudit({
    required Set<ProfileId> registryProfileIds,
    required Set<ProfileId> envelopeProfileIds,
  })  : registryProfileIds = Set.unmodifiable(registryProfileIds),
        envelopeProfileIds = Set.unmodifiable(envelopeProfileIds),
        profilesMissingEnvelopes = Set.unmodifiable(
          registryProfileIds.difference(envelopeProfileIds),
        ),
        orphanedEnvelopes = Set.unmodifiable(
          envelopeProfileIds.difference(registryProfileIds),
        );

  final Set<ProfileId> registryProfileIds;
  final Set<ProfileId> envelopeProfileIds;
  final Set<ProfileId> profilesMissingEnvelopes;
  final Set<ProfileId> orphanedEnvelopes;

  bool get isConsistent =>
      profilesMissingEnvelopes.isEmpty && orphanedEnvelopes.isEmpty;
}

/// Resolves profile inventory, audits orphan records, and delegates rotation
/// and crash recovery.
class MasterPasswordRotationCoordinator {
  MasterPasswordRotationCoordinator({
    required ProfileRegistry registry,
    required ProfileKeyEnvelopeService envelopes,
    required MasterPasswordRotationService rotation,
    ProfileKeyEnvelopeInventory? inventory,
  })  : _registry = registry,
        _envelopes = envelopes,
        _rotation = rotation,
        _inventory = inventory;

  final ProfileRegistry _registry;
  final ProfileKeyEnvelopeService _envelopes;
  final MasterPasswordRotationService _rotation;
  final ProfileKeyEnvelopeInventory? _inventory;

  Future<List<ProfileId>> listProfilesWithDatabaseKeys() async {
    final profiles = await _registry.listProfiles(includeArchived: true);
    final result = <ProfileId>[];
    for (final profile in profiles) {
      final id = ProfileId(profile.id);
      if (await _envelopes.contains(id)) result.add(id);
    }
    return List.unmodifiable(result);
  }

  /// Audits all profiles, including archived ones. Throws if the configured
  /// envelope store cannot enumerate records rather than claiming a partial
  /// audit is complete.
  Future<ProfileKeyInventoryAudit> auditKeyInventory() async {
    final inventory = _inventory;
    if (inventory == null) {
      throw UnsupportedError(
        'The configured profile key store does not support inventory audits.',
      );
    }
    final profiles = await _registry.listProfiles(includeArchived: true);
    final registryIds =
        profiles.map((profile) => ProfileId(profile.id)).toSet();
    final envelopeIds = await inventory.listProfileIdsWithEnvelopes();
    return ProfileKeyInventoryAudit(
      registryProfileIds: registryIds,
      envelopeProfileIds: envelopeIds,
    );
  }

  Future<void> rotate({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (_inventory != null) {
      final audit = await auditKeyInventory();
      if (audit.orphanedEnvelopes.isNotEmpty) {
        throw StateError(
          'Orphaned wrapped profile keys were found. Resolve the profile inventory before changing the master password.',
        );
      }
    }
    final profileIds = await listProfilesWithDatabaseKeys();
    if (profileIds.isEmpty) {
      throw StateError('No profiles with wrapped database keys were found.');
    }
    await _rotation.rotate(
      currentPassword: currentPassword,
      newPassword: newPassword,
      profileIds: profileIds,
    );
  }

  Future<bool> recoverBeforeProfileUnlock() =>
      _rotation.recoverPendingRotation();
}
