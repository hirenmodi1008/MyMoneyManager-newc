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

class ReceiptsDescriptorRelativeEntryEvidence {
  const ReceiptsDescriptorRelativeEntryEvidence({
    required this.name,
    required this.kind,
    required this.identity,
    required this.parentDescriptorIdentity,
    required this.openedWithNoFollow,
    required this.verifiedFromPinnedParent,
  });

  final String name;
  final ReceiptsInspectionEntryKind kind;
  final ReceiptsDirectoryObjectIdentity? identity;
  final ReceiptsDirectoryObjectIdentity parentDescriptorIdentity;
  final bool openedWithNoFollow;
  final bool verifiedFromPinnedParent;

  bool get isVerifiedRealDirectory =>
      kind == ReceiptsInspectionEntryKind.directory &&
      identity?.entryKind == ReceiptsInspectionEntryKind.directory &&
      identity?.isUsable == true &&
      parentDescriptorIdentity.isUsable &&
      openedWithNoFollow &&
      verifiedFromPinnedParent;
}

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

class ReceiptsDescriptorRelativeInspectionContract {
  const ReceiptsDescriptorRelativeInspectionContract();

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
