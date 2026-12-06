import '../database/profile_database.dart';
import '../profiles/profile_id.dart';
import '../profiles/profile_registry.dart';
import 'master_credential_service.dart';
import 'profile_key_envelope_service.dart';

/// Verifies that each encrypted profile key can actually open its SQLCipher
/// database and that the database passes integrity/profile-ownership checks.
/// This service never creates, rewrites, or deletes a database or key.
enum ProfileDatabaseVerificationStatus {
  verified,
  missingEnvelope,
  orphanedEnvelope,
  failed,
}

class ProfileDatabaseVerificationItem {
  const ProfileDatabaseVerificationItem({
    required this.profileId,
    required this.profileName,
    required this.status,
    this.error,
  });

  final String profileId;
  final String profileName;
  final ProfileDatabaseVerificationStatus status;
  final String? error;
}

class ProfileDatabaseVerificationSummary {
  const ProfileDatabaseVerificationSummary({
    required this.verified,
    required this.missingEnvelope,
    required this.orphanedEnvelope,
    required this.failed,
    required this.items,
  });

  final int verified;
  final int missingEnvelope;
  final int orphanedEnvelope;
  final int failed;
  final List<ProfileDatabaseVerificationItem> items;
}

class ProfileDatabaseKeyVerifier {
  ProfileDatabaseKeyVerifier({
    required ProfileRegistry registry,
    required MasterCredentialService credentials,
    required ProfileKeyEnvelopeService envelopes,
    required ProfileDatabaseFactory databaseFactory,
  })  : _registry = registry,
        _credentials = credentials,
        _envelopes = envelopes,
        _databaseFactory = databaseFactory;

  final ProfileRegistry _registry;
  final MasterCredentialService _credentials;
  final ProfileKeyEnvelopeService _envelopes;
  final ProfileDatabaseFactory _databaseFactory;

  Future<ProfileDatabaseVerificationSummary> verifyAll({
    required String masterPassword,
    bool includeArchived = true,
    void Function(int completed, int total, String profileName)? onProgress,
  }) async {
    if (!await _credentials.verify(masterPassword)) {
      throw StateError(
          'Master password verification failed. No databases were opened.');
    }

    final profiles =
        await _registry.listProfiles(includeArchived: includeArchived);
    final allRegisteredProfiles = includeArchived
        ? profiles
        : await _registry.listProfiles(includeArchived: true);
    final items = <ProfileDatabaseVerificationItem>[];
    var verified = 0;
    var missing = 0;
    var orphaned = 0;
    var failed = 0;
    final registeredIds =
        allRegisteredProfiles.map((profile) => profile.id).toSet();

    // Inventory is an optional store capability. When available, report
    // wrapped keys that have no corresponding registry entry instead of
    // silently overlooking keys that could otherwise be stranded.
    final envelopeIds = await _envelopes.listProfileIdsWithEnvelopes();
    if (envelopeIds != null) {
      final orphanIds = envelopeIds
          .where((id) => !registeredIds.contains(id.value))
          .toList()
        ..sort((a, b) => a.value.compareTo(b.value));
      for (final id in orphanIds) {
        items.add(ProfileDatabaseVerificationItem(
          profileId: id.value,
          profileName: 'Unregistered profile key',
          status: ProfileDatabaseVerificationStatus.orphanedEnvelope,
          error:
              'A wrapped database key exists without a profile registry record. '
              'It was not opened, changed, or deleted.',
        ));
        orphaned++;
      }
    }

    for (var index = 0; index < profiles.length; index++) {
      final profile = profiles[index];
      final id = ProfileId(profile.id);
      var status = ProfileDatabaseVerificationStatus.failed;
      String? error;
      ProfileDatabaseHandle? handle;
      List<int>? databaseKey;

      try {
        if (!await _envelopes.contains(id)) {
          status = ProfileDatabaseVerificationStatus.missingEnvelope;
          missing++;
        } else {
          final unwrappedKey = await _envelopes.unwrapDatabaseKey(
            profileId: id,
            verifiedMasterPassword: masterPassword,
          );
          // The envelope service intentionally returns an immutable list.
          // Make a short-lived mutable copy so this verifier can clear its
          // own buffer after the database open attempt.
          databaseKey = List<int>.from(unwrappedKey);
          handle = await _databaseFactory.open(id, databaseKey);
          assertProfileOwnership(requested: id, handle: handle);
          await handle.verifyIntegrity();
          status = ProfileDatabaseVerificationStatus.verified;
          verified++;
        }
      } catch (caught) {
        status = ProfileDatabaseVerificationStatus.failed;
        error = caught.toString();
        failed++;
      } finally {
        // Best-effort zeroization of the verifier's in-memory key buffer.
        // The database factory may make its own short-lived copy while opening.
        if (databaseKey != null)
          databaseKey.fillRange(0, databaseKey.length, 0);
        if (handle != null) {
          try {
            await handle.close();
          } catch (closeError) {
            if (status == ProfileDatabaseVerificationStatus.verified) {
              status = ProfileDatabaseVerificationStatus.failed;
              verified--;
              failed++;
              error = 'Database close failed: $closeError';
            }
          }
        }
      }

      items.add(ProfileDatabaseVerificationItem(
        profileId: profile.id,
        profileName: profile.name,
        status: status,
        error: error,
      ));
      onProgress?.call(index + 1, profiles.length, profile.name);
    }

    return ProfileDatabaseVerificationSummary(
      verified: verified,
      missingEnvelope: missing,
      orphanedEnvelope: orphaned,
      failed: failed,
      items: List.unmodifiable(items),
    );
  }
}
