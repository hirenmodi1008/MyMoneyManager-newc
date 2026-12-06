import '../database/profile_database.dart';
import 'profile_id.dart';

/// Small guard used by data repositories to prevent accidental cross-profile
/// reads/writes when a cached database handle survives a profile switch.
class ProfileScope {
  const ProfileScope({required this.activeProfileId});
  final ProfileId activeProfileId;

  ProfileDatabaseHandle validate(ProfileDatabaseHandle handle) {
    assertProfileOwnership(requested: activeProfileId, handle: handle);
    return handle;
  }
}
