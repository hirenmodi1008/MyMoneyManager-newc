import '../profiles/profile_id.dart';
import '../profiles/profile_registry.dart';
import '../../features/profiles/domain/profile.dart';
import 'profile_key_envelope_service.dart';
import 'profile_key_migrator.dart';
import 'profile_key_store.dart';

enum ProfileMigrationStatus {
  legacyKeyOnly,
  envelopeOnly,
  bothPresentNeedsVerification,
  noKeyFound,
}

class ProfileMigrationItem {
  const ProfileMigrationItem({
    required this.profile,
    required this.status,
    this.error,
  });

  final FinanceProfile profile;
  final ProfileMigrationStatus status;
  final String? error;

  bool get needsMigration =>
      status == ProfileMigrationStatus.legacyKeyOnly ||
      status == ProfileMigrationStatus.bothPresentNeedsVerification;
}

class ProfileMigrationProgress {
  const ProfileMigrationProgress({
    required this.completed,
    required this.total,
    required this.profileName,
    required this.succeeded,
    this.error,
  });

  final int completed;
  final int total;
  final String profileName;
  final bool succeeded;
  final String? error;
}

class ProfileMigrationSummary {
  const ProfileMigrationSummary({
    required this.migrated,
    required this.alreadyMigrated,
    required this.failed,
    required this.noKeyFound,
  });

  final int migrated;
  final int alreadyMigrated;
  final int failed;
  final int noKeyFound;

  int get processed => migrated + alreadyMigrated + failed + noKeyFound;
}

/// Coordinates per-profile key migration without changing profile databases.
/// Errors are isolated to one profile so remaining profiles can still proceed.
class ProfileMigrationManager {
  ProfileMigrationManager({
    required ProfileRegistry registry,
    required ProfileKeyStore legacyKeyStore,
    required ProfileKeyEnvelopeService envelopes,
    required ProfileKeyMigrator migrator,
  })  : _registry = registry,
        _legacyKeyStore = legacyKeyStore,
        _envelopes = envelopes,
        _migrator = migrator;

  final ProfileRegistry _registry;
  final ProfileKeyStore _legacyKeyStore;
  final ProfileKeyEnvelopeService _envelopes;
  final ProfileKeyMigrator _migrator;

  Future<List<ProfileMigrationItem>> inspect(
      {bool includeArchived = true}) async {
    final profiles =
        await _registry.listProfiles(includeArchived: includeArchived);
    final items = <ProfileMigrationItem>[];
    for (final profile in profiles) {
      final id = ProfileId(profile.id);
      try {
        final hasLegacy = await _legacyKeyStore.containsWrappedKey(id);
        final hasEnvelope = await _envelopes.contains(id);
        final status = switch ((hasLegacy, hasEnvelope)) {
          (true, false) => ProfileMigrationStatus.legacyKeyOnly,
          (false, true) => ProfileMigrationStatus.envelopeOnly,
          (true, true) => ProfileMigrationStatus.bothPresentNeedsVerification,
          (false, false) => ProfileMigrationStatus.noKeyFound,
        };
        items.add(ProfileMigrationItem(profile: profile, status: status));
      } catch (error) {
        items.add(ProfileMigrationItem(
          profile: profile,
          status: ProfileMigrationStatus.noKeyFound,
          error: 'Unable to inspect secure key state: $error',
        ));
      }
    }
    return List.unmodifiable(items);
  }

  Future<ProfileMigrationSummary> migrateAll({
    required String masterPassword,
    bool includeArchived = true,
    void Function(ProfileMigrationProgress progress)? onProgress,
  }) async {
    final items = await inspect(includeArchived: includeArchived);
    var migrated = 0;
    var alreadyMigrated = 0;
    var failed = 0;
    var noKeyFound = 0;
    var completed = 0;

    for (final item in items) {
      var succeeded = false;
      String? error = item.error;
      if (error != null) {
        failed++;
      } else if (item.status == ProfileMigrationStatus.envelopeOnly) {
        alreadyMigrated++;
        succeeded = true;
      } else if (item.status == ProfileMigrationStatus.noKeyFound) {
        noKeyFound++;
      } else {
        try {
          final result = await _migrator.migrate(
            profileId: ProfileId(item.profile.id),
            masterPassword: masterPassword,
          );
          if (result == ProfileKeyMigrationResult.migrated) {
            migrated++;
          } else {
            alreadyMigrated++;
          }
          succeeded = true;
        } catch (caught) {
          failed++;
          error = caught.toString();
        }
      }
      completed++;
      onProgress?.call(ProfileMigrationProgress(
        completed: completed,
        total: items.length,
        profileName: item.profile.name,
        succeeded: succeeded,
        error: error,
      ));
    }

    return ProfileMigrationSummary(
      migrated: migrated,
      alreadyMigrated: alreadyMigrated,
      failed: failed,
      noKeyFound: noKeyFound,
    );
  }
}
