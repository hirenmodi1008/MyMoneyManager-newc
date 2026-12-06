/// Design-only contract for a future native selected-receipts directory swap.
///
/// This file deliberately does not invoke a MethodChannel or perform I/O.
/// Android and iOS adapters must independently implement and pass the contract
/// before a receipts installation executor can be considered.
enum NativeReceiptsDirectoryTransactionOperation {
  acquireProfileTransactionLock,
  inspectDirectoryTransaction,
  preserveOriginalDirectoryNoReplace,
  promoteSelectedDirectoryNoReplace,
  syncAffectedParentDirectories,
  releaseProfileTransactionLock,
}

enum NativeReceiptsDirectoryTransactionState {
  originalOnly,
  originalAndSelected,
  selectedOnly,
  neither,
  unsafeOrUnknown,
  unavailable,
}

enum NativeReceiptsDirectoryEntryKind {
  missing,
  directory,
  regularFile,
  symbolicLink,
  special,
  unknown,
}

enum NativeReceiptsDirectoryTransactionFailure {
  invalidProfileBinding,
  invalidGeneratedName,
  pathOutsidePrivateRoots,
  symbolicLinkOrReparsePoint,
  unexpectedEntryType,
  filesystemIdentityMismatch,
  crossFilesystemOperation,
  destinationAlreadyExists,
  lockUnavailable,
  descriptorRelativeOperationUnavailable,
  atomicNoReplaceUnavailable,
  durabilitySyncFailed,
  stateUnavailable,
  platformAdapterUnavailable,
}

/// Only opaque, app-generated identifiers are accepted by the future adapter.
/// Paths are intentionally absent: native code derives both roots itself.
class NativeReceiptsDirectoryTransactionBinding {
  const NativeReceiptsDirectoryTransactionBinding({
    required this.profileId,
    required this.transactionId,
    required this.originalDirectoryName,
    required this.selectedDirectoryName,
  });

  final String profileId;
  final String transactionId;
  final String originalDirectoryName;
  final String selectedDirectoryName;

  bool get containsNoCallerSuppliedPaths => true;

  bool get hasValidGeneratedNames {
    final generatedName = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
    return profileId.isNotEmpty &&
        transactionId.isNotEmpty &&
        generatedName.hasMatch(originalDirectoryName) &&
        generatedName.hasMatch(selectedDirectoryName) &&
        originalDirectoryName != selectedDirectoryName;
  }
}

/// Read-only result. An unavailable or unsafe state must never be interpreted
/// as permission to retry, overwrite, delete, or complete the transaction.
class NativeReceiptsDirectoryTransactionInspection {
  const NativeReceiptsDirectoryTransactionInspection({
    required this.state,
    required this.originalEntryKind,
    required this.selectedEntryKind,
    required this.sameFilesystem,
    required this.descriptorRelativeNoFollowInspection,
    required this.detailCode,
  });

  final NativeReceiptsDirectoryTransactionState state;
  final NativeReceiptsDirectoryEntryKind originalEntryKind;
  final NativeReceiptsDirectoryEntryKind selectedEntryKind;
  final bool sameFilesystem;
  final bool descriptorRelativeNoFollowInspection;
  final NativeReceiptsDirectoryTransactionFailure? detailCode;

  bool get isReadOnly => true;
  bool get mayRetryAutomatically => false;
  bool get mayDeleteAutomatically => false;
  bool get mayOverwriteAutomatically => false;
  bool get isSafeToProceed =>
      state == NativeReceiptsDirectoryTransactionState.originalOnly &&
      sameFilesystem &&
      descriptorRelativeNoFollowInspection &&
      originalEntryKind == NativeReceiptsDirectoryEntryKind.directory &&
      selectedEntryKind == NativeReceiptsDirectoryEntryKind.directory &&
      detailCode == null;
}

/// Capability declaration for review only. It is not evidence that the native
/// implementation exists or that a platform has passed device-level testing.
class NativeReceiptsDirectoryTransactionCapabilityContract {
  const NativeReceiptsDirectoryTransactionCapabilityContract();

  List<NativeReceiptsDirectoryTransactionOperation> get requiredOperations =>
      const [
        NativeReceiptsDirectoryTransactionOperation
            .acquireProfileTransactionLock,
        NativeReceiptsDirectoryTransactionOperation.inspectDirectoryTransaction,
        NativeReceiptsDirectoryTransactionOperation
            .preserveOriginalDirectoryNoReplace,
        NativeReceiptsDirectoryTransactionOperation
            .promoteSelectedDirectoryNoReplace,
        NativeReceiptsDirectoryTransactionOperation
            .syncAffectedParentDirectories,
        NativeReceiptsDirectoryTransactionOperation
            .releaseProfileTransactionLock,
      ];

  bool get requiresLockHeldAcrossWholeTransaction => true;
  bool get requiresDescriptorRelativeNoFollowInspection => true;
  bool get requiresAtomicNoReplaceDirectoryRename => true;
  bool get requiresSameFilesystem => true;
  bool get requiresFsyncOfEveryAffectedParentAfterEachRename => true;
  bool get nativeAdapterImplemented => false;
  bool get androidVerified => false;
  bool get iosVerified => false;
  bool get canExecute => false;
  bool get canInstallReceipts => false;
  bool get canReplaceCanonicalDirectory => false;
  bool get canAppendJournal => false;
  bool get canRollback => false;
  bool get canDeleteArtifacts => false;
}
