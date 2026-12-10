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

/// Physical directory layouts. Journal phase must also be checked before any
/// recovery decision; identical layouts can occur during forward and rollback.
enum NativeReceiptsDirectoryTransactionState {
  initialReady,
  originalPreserved,
  selectedInstalled,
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

/// Stable identity from a descriptor opened relative to a pinned parent.
/// Missing entries have no identity. Every existing entry must report both
/// device and inode, even when its kind is unsafe.
class NativeReceiptsDirectoryEntryEvidence {
  const NativeReceiptsDirectoryEntryEvidence({
    required this.kind,
    required this.device,
    required this.inode,
  });

  final NativeReceiptsDirectoryEntryKind kind;
  final int? device;
  final int? inode;

  bool get hasValidIdentity =>
      kind == NativeReceiptsDirectoryEntryKind.missing
          ? device == null && inode == null
          : device != null && inode != null;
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

/// Read-only C/O/S inspection. C is the canonical destination, O is the
/// preserved original generation, and S is the selected staged generation.
/// This result never grants mutation, retry, rollback, or deletion authority.
class NativeReceiptsDirectoryTransactionInspection {
  const NativeReceiptsDirectoryTransactionInspection({
    required this.canonical,
    required this.original,
    required this.selected,
    required this.canonicalParentDevice,
    required this.canonicalParentInode,
    required this.stagingParentDevice,
    required this.stagingParentInode,
    required this.sameFilesystem,
    required this.descriptorRelativeNoFollowInspection,
    required this.allDescriptorsRevalidated,
    required this.detailCode,
  });

  final NativeReceiptsDirectoryEntryEvidence canonical;
  final NativeReceiptsDirectoryEntryEvidence original;
  final NativeReceiptsDirectoryEntryEvidence selected;
  final int? canonicalParentDevice;
  final int? canonicalParentInode;
  final int? stagingParentDevice;
  final int? stagingParentInode;
  final bool sameFilesystem;
  final bool descriptorRelativeNoFollowInspection;
  final bool allDescriptorsRevalidated;
  final NativeReceiptsDirectoryTransactionFailure? detailCode;

  bool get isReadOnly => true;
  bool get mayRetryAutomatically => false;
  bool get mayDeleteAutomatically => false;
  bool get mayOverwriteAutomatically => false;
  bool get mayRollbackAutomatically => false;

  bool get hasCompleteIdentityEvidence =>
      canonical.hasValidIdentity &&
      original.hasValidIdentity &&
      selected.hasValidIdentity &&
      canonicalParentDevice != null &&
      canonicalParentInode != null &&
      stagingParentDevice != null &&
      stagingParentInode != null &&
      sameFilesystem &&
      canonicalParentDevice == stagingParentDevice &&
      descriptorRelativeNoFollowInspection &&
      allDescriptorsRevalidated;

  bool get _distinctExistingDirectoryIdentities {
    final entries = [canonical, original, selected]
        .where((entry) => entry.kind == NativeReceiptsDirectoryEntryKind.directory)
        .toList(growable: false);
    final identities = entries
        .map((entry) => '${entry.device}:${entry.inode}')
        .toSet();
    return identities.length == entries.length;
  }

  NativeReceiptsDirectoryTransactionState get state {
    if (detailCode == NativeReceiptsDirectoryTransactionFailure
            .platformAdapterUnavailable ||
        detailCode == NativeReceiptsDirectoryTransactionFailure
            .descriptorRelativeOperationUnavailable ||
        detailCode == NativeReceiptsDirectoryTransactionFailure.stateUnavailable) {
      return NativeReceiptsDirectoryTransactionState.unavailable;
    }
    if (detailCode != null ||
        !hasCompleteIdentityEvidence ||
        !_distinctExistingDirectoryIdentities) {
      return NativeReceiptsDirectoryTransactionState.unsafeOrUnknown;
    }

    if (canonical.kind == NativeReceiptsDirectoryEntryKind.directory &&
        original.kind == NativeReceiptsDirectoryEntryKind.missing &&
        selected.kind == NativeReceiptsDirectoryEntryKind.directory) {
      return NativeReceiptsDirectoryTransactionState.initialReady;
    }
    if (canonical.kind == NativeReceiptsDirectoryEntryKind.missing &&
        original.kind == NativeReceiptsDirectoryEntryKind.directory &&
        selected.kind == NativeReceiptsDirectoryEntryKind.directory) {
      return NativeReceiptsDirectoryTransactionState.originalPreserved;
    }
    if (canonical.kind == NativeReceiptsDirectoryEntryKind.directory &&
        original.kind == NativeReceiptsDirectoryEntryKind.directory &&
        selected.kind == NativeReceiptsDirectoryEntryKind.missing) {
      return NativeReceiptsDirectoryTransactionState.selectedInstalled;
    }
    return NativeReceiptsDirectoryTransactionState.unsafeOrUnknown;
  }

  /// This only says the physical layout is a valid preflight candidate.
  /// Journal binding, authentication and explicit transaction authorization
  /// remain separate mandatory gates.
  bool get isSafeToProceed =>
      state == NativeReceiptsDirectoryTransactionState.initialReady;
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
  bool get requiresCanonicalOriginalSelectedEntries => true;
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
