class ProfileNotFoundException implements Exception {
  const ProfileNotFoundException(this.profileId);
  final String profileId;
  @override
  String toString() => 'Profile not found: $profileId';
}

class ProfileIsolationException implements Exception {
  const ProfileIsolationException(this.message);
  final String message;
  @override
  String toString() => 'Profile isolation violation: $message';
}

class DuplicateProfileNameException implements Exception {
  const DuplicateProfileNameException(this.name);
  final String name;
  @override
  String toString() => 'A profile named "$name" already exists.';
}
