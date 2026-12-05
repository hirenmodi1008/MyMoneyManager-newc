/// Design-only contract for descriptor-relative inspection of receipt roots.
///
/// No filesystem access is performed here. Native implementations must pin
/// trusted directory descriptors and inspect every child relative to them.
enum ReceiptsInspectionEntryKind {
  missing,
  directory,
  regularFile,
  symbolicLink,
  special,
  unknown,
}

enum ReceiptsInspectionFailure {
  invalidProfileBinding,
  invalidGeneratedName,
  rootUnavailable,
  rootNotDirectory,
  pathComponentMissing,
  symbolicLinkDetected,
  unexpectedEntryType,
  descriptorRelativeOperationUnavailable,
  identityChangedDuringInspection,
  filesystemIdentityUnavailable,
  filesystemMismatch,
  permissionDenied,
  ioFailure,
  platformUnavailable,
}

/// A filesystem identity is meaningful only when it came from fstat on an
/// opened descriptor, not from a prior path-based stat/lstat call.
class ReceiptsDirectoryObjectIdentity {
  const ReceiptsDirectoryObjectIdentity({
    required this.deviceId,
    required this.inode,
    required this.entryKind,
  });

  final int deviceId;
  final int inode;
  final ReceiptsInspectionEntryKind entryKind;

  bool get isUsable => deviceId >= 0 && inode > 0;
}

/// Evidence for one directory entry, obtained relative to an already-open
/// parent descriptor with no-follow semantics.
class ReceiptsDescriptorRelativeEntryEvidence {
  const ReceiptsDescriptorRelativeEntryEvidence({
    required this.name,
    required this.kind,
    required this.identity,
    required this.parentDescriptorIdentity,
    required this.openedWithNoFollow,
    required this inspectedRelativeToPinnedParent,
  });

  final String name;
  final ReceiptsInspectionEntryKind kind;
  final ReceiptsDirectoryObjectIdentity? identity;
  final ReceiptsDirectoryObjectIdentity parentDescriptorIdentity;
  final bool openedWithNoFollow;
  final bool inspectedRelativeToPinnedParent;

  bool get isVerifiedRealDirectory =>
      kind == ReceiptsInspectionEntryKind.directory &&
      identity?.entryKind == ReceiptsInspectionEntryKind.directory &&
      identity?.isUsable == true &&
      parentDescriptorIdentity.isUsable &&
      openedWithNoFollow &&
      inspectedRelativeToPinnedParent;
}

/// Combined inspection evidence for the trusted profile receipts root and the
/// generated staging child. Paths are intentionally not accepted as inputs.
class ReceiptsDescriptorRelativeInspectionReport {
  const ReceiptsDescriptorRelativeInspectionReport({
    required this.profileId,
    required this.transactionId,
    required this.canonicalProfileRoot,
    required this.canonicalReceiptsDirectory,
    required this.stagingRoot,
    required this.selectedReceiptsDirectory,
    required this.sameFilesystem,
    required this.descriptorRelativeTraversal,
    required this.allComponentsNoFollow,
    required this.revalidatedDescriptorIdentity,
    required this.failure,
  });

  final String profileId;
  final String transactionId;
  final ReceiptsDescriptorRelativeEntryEvidence canonicalProfileRoot;
  final ReceiptsDescriptorRelativeEntryEvidence canonicalReceiptsDirectory;
  final ReceiptsDescriptorRelativeEntryEvidence stagingRoot;
  final ReceiptsDescriptorRelativeEntryEvidence selectedReceiptsDirectory;
  final bool sameFilesystem;
  final bool descriptorRelativeTraversal;
  final bool allComponentsNoFollow;
  final bool revalidatedDescriptorIdentity;
  final ReceiptsInspectionFailure? failure;

  bool get isReadOnly => true;
  bool get mayMutateFilesystem => false;
  bool get mayAppendJournal => false;
  bool get mayRetryAutomatically => false;
  bool get mayDeleteAutomatically => false;

  bool get inspectionVerified =>
      failure == null &&
      descriptorRelativeTraversal &&
      allComponentsNoFollow &&
      revalidatedDescriptorIdentity &&
      sameFilesystem &&
      canonicalProfileRoot.isVerifiedRealDirectory &&
      canonicalReceiptsDirectory.isVerifiedRealDirectory &&
      stagingRoot.isVerifiedRealDirectory &&
      selectedReceiptsDirectory.isVerifiedRealDirectory &&
      canonicalReceiptsDirectory.identity?.deviceId ==
          selectedReceiptsDirectory.identity?.deviceId;

  bool get canExecuteDirectoryTransaction => false;
}

/// Requirements for a future native implementation. This is not a runtime
/// capability probe and does not assert that the APIs exist on either platform.
class ReceiptsDescriptorRelativeInspectionContract {
  const ReceiptsDescriptorRelativeInspectionContract();

  /// Trusted Android root sources for a future implementation. These are
  /// design requirements, not currently available native capabilities.
  List<String> get requiredAndroidTrustedRootSources => const [
        'Context-derived application documents directory for private_receipts/<profile UUIDv4>',
        'Context-derived noBackupFilesDir for restore_staging/<generated extracted directory>',
        'verify documents-directory mapping against getApplicationDocumentsDirectory before JNI integration',
      ];

  List<String> get requiredNativePrimitives => const [
        'open trusted root directory descriptor',
        'openat each path component with O_DIRECTORY | O_NOFOLLOW',
        'fstat every opened descriptor',
        'fstatat child entries with AT_SYMLINK_NOFOLLOW',
        'compare descriptor identity before and after traversal',
        'compare st_dev for source and destination parent directories',
        'retain pinned parent descriptors through inspection',
        'close every descriptor on all success and error paths',
      ];

  bool get acceptsArbitraryAbsolutePaths => false;
  bool get requiresProfileUuidValidation => true;
  bool get requiresGeneratedTransactionNameValidation => true;
  bool get requiresNoFollowForEveryComponent => true;
  bool get requiresDescriptorIdentityRevalidation => true;
  bool get requiresSameFilesystemIdentity => true;
  bool get nativeImplementationPresent => false;
  bool get androidVerified => false;
  bool get iosVerified => false;
  bool get canExecute => false;
}
