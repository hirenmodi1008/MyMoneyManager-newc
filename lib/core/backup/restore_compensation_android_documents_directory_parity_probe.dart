/// Flutter-only placeholder for Android documents-directory identity parity.
///
/// The previous implementation called a Kotlin platform channel to compare
/// filesystem device/inode identities. That bridge is intentionally no longer
/// invoked by Dart under the project's Flutter-first policy.
///
/// Flutter's public path_provider API resolves a path, but does not expose a
/// race-resistant directory-object identity comparison. Until a supported
/// Flutter/Dart implementation can provide that guarantee, this probe returns
/// unavailable and restore directory transactions remain disabled.
class AndroidDocumentsDirectoryParityReport {
  const AndroidDocumentsDirectoryParityReport({
    required this.available,
    required this.sameDirectoryObject,
    required this.trustedDeviceId,
    required this.trustedInode,
    required this.candidateDeviceId,
    required this.candidateInode,
    required this.errorNumber,
  });

  const AndroidDocumentsDirectoryParityReport.unavailable()
      : available = false,
        sameDirectoryObject = false,
        trustedDeviceId = null,
        trustedInode = null,
        candidateDeviceId = null,
        candidateInode = null,
        errorNumber = null;

  final bool available;
  final bool sameDirectoryObject;
  final int? trustedDeviceId;
  final int? trustedInode;
  final int? candidateDeviceId;
  final int? candidateInode;
  final int? errorNumber;

  bool get verifiedSameDirectory =>
      available &&
      sameDirectoryObject &&
      trustedDeviceId != null &&
      trustedInode != null &&
      candidateDeviceId == trustedDeviceId &&
      candidateInode == trustedInode;
}

/// This class deliberately performs no platform-channel or native call.
class RestoreCompensationAndroidDocumentsDirectoryParityProbe {
  Future<AndroidDocumentsDirectoryParityReport> inspect({
    required String documentsCandidatePath,
  }) async {
    if (documentsCandidatePath.isEmpty ||
        !documentsCandidatePath.startsWith('/')) {
      throw ArgumentError('Documents candidate must be an absolute path.');
    }

    return const AndroidDocumentsDirectoryParityReport.unavailable();
  }
}
