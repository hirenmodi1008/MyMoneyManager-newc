import 'dart:async';

import '../../features/profiles/domain/profile.dart';
import 'profile_exceptions.dart';
import 'profile_id.dart';

/// Persistence contract. Implementations must encrypt registry contents at rest.
abstract interface class ProfileRegistryStore {
  Future<List<FinanceProfile>> readAll();
  Future<void> writeAll(List<FinanceProfile> profiles);
}

/// Profile lifecycle and selection rules. Storage is injected so a plaintext
/// or in-memory implementation cannot accidentally be mistaken for production.
class ProfileRegistry {
  ProfileRegistry(this._store);

  final ProfileRegistryStore _store;
  String? _activeProfileId;
  Future<void> _mutationTail = Future<void>.value();

  String? get activeProfileId => _activeProfileId;

  /// Serializes registry read-modify-write operations so concurrent profile
  /// creation, rename, archive and compensation cannot overwrite one another.
  Future<T> _serializeMutation<T>(Future<T> Function() operation) async {
    final previous = _mutationTail;
    final release = Completer<void>();
    _mutationTail = release.future;
    await previous;
    try {
      return await operation();
    } finally {
      release.complete();
    }
  }

  Future<List<FinanceProfile>> listProfiles({
    bool includeArchived = false,
  }) async {
    await _mutationTail;
    final profiles = await _store.readAll();
    return profiles
        .where((profile) => includeArchived || !profile.isArchived)
        .toList(growable: false);
  }

  Future<FinanceProfile> create({
    required String name,
    int iconCodePoint = 0xe491,
    int colorValue = 0xff6750a4,
    DateTime? now,
  }) =>
      _serializeMutation(() async {
        final normalized = name.trim();
        if (normalized.isEmpty) {
          throw ArgumentError.value(name, 'name', 'Name cannot be empty');
        }
        final profiles = await _store.readAll();
        if (profiles.any((profile) =>
            !profile.isArchived &&
            profile.name.toLowerCase() == normalized.toLowerCase())) {
          throw DuplicateProfileNameException(normalized);
        }
        final profile = FinanceProfile(
          id: ProfileId.generate().value,
          name: normalized,
          createdAt: now ?? DateTime.now().toUtc(),
          iconCodePoint: iconCodePoint,
          colorValue: colorValue,
        );
        await _store.writeAll([...profiles, profile]);
        _activeProfileId ??= profile.id;
        return profile;
      });

  Future<void> select(String profileId) => _serializeMutation(() async {
        final profiles = await _store.readAll();
        final exists = profiles.any(
          (profile) => profile.id == profileId && !profile.isArchived,
        );
        if (!exists) throw ProfileNotFoundException(profileId);
        _activeProfileId = profileId;
      });

  /// Removes a profile record only when its database provisioning has
  /// already been proven to have left no recoverable database key behind.
  ///
  /// Callers must first confirm that the provisioner has no wrapped key for
  /// [profileId]. This is a compensation operation for a just-created profile,
  /// not a general-purpose profile deletion API.
  Future<void> removeAfterFailedProvisioning(String profileId) =>
      _serializeMutation(() async {
        final profiles = await _store.readAll();
        final exists = profiles.any((profile) => profile.id == profileId);
        if (!exists) return;
        await _store.writeAll(
          profiles
              .where((profile) => profile.id != profileId)
              .toList(growable: false),
        );
        if (_activeProfileId == profileId) _activeProfileId = null;
      });

  Future<void> rename(String profileId, String newName) =>
      _serializeMutation(() async {
        final normalized = newName.trim();
        if (normalized.isEmpty) {
          throw ArgumentError.value(
            newName,
            'newName',
            'Name cannot be empty',
          );
        }
        final profiles = await _store.readAll();
        if (profiles.any((profile) =>
            profile.id != profileId &&
            !profile.isArchived &&
            profile.name.toLowerCase() == normalized.toLowerCase())) {
          throw DuplicateProfileNameException(normalized);
        }
        var found = false;
        final updated = profiles.map((profile) {
          if (profile.id != profileId) return profile;
          found = true;
          return profile.copyWith(name: normalized);
        }).toList(growable: false);
        if (!found) throw ProfileNotFoundException(profileId);
        await _store.writeAll(updated);
      });

  Future<void> archive(String profileId) => _serializeMutation(() async {
        final profiles = await _store.readAll();
        final activeCount =
            profiles.where((profile) => !profile.isArchived).length;
        final target =
            profiles.where((profile) => profile.id == profileId).firstOrNull;
        if (target == null) throw ProfileNotFoundException(profileId);
        if (!target.isArchived && activeCount <= 1) {
          throw StateError('At least one active profile must remain.');
        }
        await _store.writeAll(
          profiles
              .map((profile) => profile.id == profileId
                  ? profile.copyWith(isArchived: true)
                  : profile)
              .toList(growable: false),
        );
        if (_activeProfileId == profileId) {
          _activeProfileId = profiles
              .where((profile) => profile.id != profileId && !profile.isArchived)
              .firstOrNull
              ?.id;
        }
      });
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
