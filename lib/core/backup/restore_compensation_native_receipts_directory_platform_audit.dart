/// Source-reviewed platform capability inventory for receipts directory swaps.
///
/// This is a review artifact, not a runtime probe. Values describe the checked-in
/// bridge source and deliberately do not grant execution authority.
enum ReceiptsDirectoryPlatform { android, ios }

class ReceiptsDirectoryPlatformReview {
  const ReceiptsDirectoryPlatformReview({
    required this.platform,
    required this.hasNativeBridge,
    required this.hasDurableFileSync,
    required this.hasDurableDirectorySync,
    required this.hasJournalScopedLock,
    required this.hasWholeDirectoryTransactionLock,
    required this.hasNoReplaceRegularFilePromotion,
    required this.hasAtomicNoReplaceRegularFileRename,
    required this.hasNoReplaceDirectoryPromotion,
    required this.hasDescriptorRelativeNoFollowTraversal,
    required this.hasSameFilesystemIdentityCheck,
    required this.hasInterruptedDirectoryTransactionInspection,
  });

  final ReceiptsDirectoryPlatform platform;
  final bool hasNativeBridge;
  final bool hasDurableFileSync;
  final bool hasDurableDirectorySync;
  final bool hasJournalScopedLock;
  final bool hasWholeDirectoryTransactionLock;
  final bool hasNoReplaceRegularFilePromotion;
  final bool hasAtomicNoReplaceRegularFileRename;
  final bool hasNoReplaceDirectoryPromotion;
  final bool hasDescriptorRelativeNoFollowTraversal;
  final bool hasSameFilesystemIdentityCheck;
  final bool hasInterruptedDirectoryTransactionInspection;

  bool get directoryTransactionReady =>
      hasNativeBridge &&
      hasDurableFileSync &&
      hasDurableDirectorySync &&
      hasWholeDirectoryTransactionLock &&
      hasNoReplaceDirectoryPromotion &&
      hasDescriptorRelativeNoFollowTraversal &&
      hasSameFilesystemIdentityCheck &&
      hasInterruptedDirectoryTransactionInspection;

  // Source integration is not a substitute for an Android/iOS build and
  // device-level fault-injection verification.
  bool get canExecuteReceiptsInstallation => false;
}

class RestoreCompensationNativeReceiptsDirectoryPlatformAudit {
  bool get androidAdapterCompiledAndDeviceVerified => false;
  bool get iosAdapterCompiledAndDeviceVerified => false;
  bool get bothPlatformsRuntimeVerified =>
      androidAdapterCompiledAndDeviceVerified &&
      iosAdapterCompiledAndDeviceVerified;
  const RestoreCompensationNativeReceiptsDirectoryPlatformAudit();

  ReceiptsDirectoryPlatformReview get android =>
      const ReceiptsDirectoryPlatformReview(
        platform: ReceiptsDirectoryPlatform.android,
        hasNativeBridge: true,
        hasDurableFileSync: true,
        hasDurableDirectorySync: true,
        hasJournalScopedLock: true,
        hasWholeDirectoryTransactionLock: true,
        hasNoReplaceRegularFilePromotion: true,
        hasAtomicNoReplaceRegularFileRename: false,
        hasNoReplaceDirectoryPromotion: true,
        hasDescriptorRelativeNoFollowTraversal: true,
        hasSameFilesystemIdentityCheck: true,
        hasInterruptedDirectoryTransactionInspection: true,
      );

  ReceiptsDirectoryPlatformReview get ios =>
      const ReceiptsDirectoryPlatformReview(
        platform: ReceiptsDirectoryPlatform.ios,
        hasNativeBridge: true,
        hasDurableFileSync: true,
        hasDurableDirectorySync: true,
        hasJournalScopedLock: true,
        hasWholeDirectoryTransactionLock: false,
        hasNoReplaceRegularFilePromotion: true,
        hasAtomicNoReplaceRegularFileRename: true,
        hasNoReplaceDirectoryPromotion: false,
        hasDescriptorRelativeNoFollowTraversal: false,
        hasSameFilesystemIdentityCheck: false,
        hasInterruptedDirectoryTransactionInspection: false,
      );

  bool get bothPlatformsReady =>
      android.directoryTransactionReady && ios.directoryTransactionReady;

  bool get canExecuteReceiptsInstallation => false;
}
