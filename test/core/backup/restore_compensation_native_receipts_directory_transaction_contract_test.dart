import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_native_receipts_directory_transaction_contract.dart';

void main() {
  const missing = NativeReceiptsDirectoryEntryEvidence(
    kind: NativeReceiptsDirectoryEntryKind.missing,
    device: null,
    inode: null,
  );

  const canonicalOld = NativeReceiptsDirectoryEntryEvidence(
    kind: NativeReceiptsDirectoryEntryKind.directory,
    device: 7,
    inode: 101,
  );

  const selectedNew = NativeReceiptsDirectoryEntryEvidence(
    kind: NativeReceiptsDirectoryEntryKind.directory,
    device: 7,
    inode: 202,
  );

  const preservedOld = NativeReceiptsDirectoryEntryEvidence(
    kind: NativeReceiptsDirectoryEntryKind.directory,
    device: 7,
    inode: 101,
  );

  NativeReceiptsDirectoryTransactionInspection inspection({
    required NativeReceiptsDirectoryEntryEvidence canonical,
    required NativeReceiptsDirectoryEntryEvidence original,
    required NativeReceiptsDirectoryEntryEvidence selected,
    bool sameFilesystem = true,
    bool descriptorRelative = true,
    bool descriptorsRevalidated = true,
    NativeReceiptsDirectoryTransactionFailure? detailCode,
    int canonicalParentDevice = 7,
    int stagingParentDevice = 7,
  }) =>
      NativeReceiptsDirectoryTransactionInspection(
        canonical: canonical,
        original: original,
        selected: selected,
        canonicalParentDevice: canonicalParentDevice,
        canonicalParentInode: 11,
        stagingParentDevice: stagingParentDevice,
        stagingParentInode: 22,
        sameFilesystem: sameFilesystem,
        descriptorRelativeNoFollowInspection: descriptorRelative,
        allDescriptorsRevalidated: descriptorsRevalidated,
        detailCode: detailCode,
      );

  group('NativeReceiptsDirectoryTransactionBinding', () {
    test('accepts opaque generated names and no caller paths', () {
      const binding = NativeReceiptsDirectoryTransactionBinding(
        profileId: 'profile-1',
        transactionId: 'txn_123',
        originalDirectoryName: 'original_receipts_123',
        selectedDirectoryName: 'selected_receipts_123',
      );

      expect(binding.hasValidGeneratedNames, isTrue);
      expect(binding.containsNoCallerSuppliedPaths, isTrue);
    });

    test('rejects path-like or colliding names', () {
      const traversal = NativeReceiptsDirectoryTransactionBinding(
        profileId: 'profile-1',
        transactionId: 'txn_123',
        originalDirectoryName: '../receipts',
        selectedDirectoryName: 'selected_receipts_123',
      );
      const collision = NativeReceiptsDirectoryTransactionBinding(
        profileId: 'profile-1',
        transactionId: 'txn_123',
        originalDirectoryName: 'same_name',
        selectedDirectoryName: 'same_name',
      );

      expect(traversal.hasValidGeneratedNames, isFalse);
      expect(collision.hasValidGeneratedNames, isFalse);
    });
  });

  group('NativeReceiptsDirectoryTransactionInspection', () {
    test('initial C/O/S layout is the only safe preflight candidate', () {
      final result = inspection(
        canonical: canonicalOld,
        original: missing,
        selected: selectedNew,
      );

      expect(result.state, NativeReceiptsDirectoryTransactionState.initialReady);
      expect(result.hasCompleteIdentityEvidence, isTrue);
      expect(result.isSafeToProceed, isTrue);
      expect(result.isReadOnly, isTrue);
      expect(result.mayRetryAutomatically, isFalse);
      expect(result.mayDeleteAutomatically, isFalse);
      expect(result.mayOverwriteAutomatically, isFalse);
      expect(result.mayRollbackAutomatically, isFalse);
    });

    test('post-preserve layout is identified without granting execution', () {
      final result = inspection(
        canonical: missing,
        original: preservedOld,
        selected: selectedNew,
      );

      expect(
        result.state,
        NativeReceiptsDirectoryTransactionState.originalPreserved,
      );
      expect(result.isSafeToProceed, isFalse);
    });

    test('post-promotion layout is identified without granting execution', () {
      final result = inspection(
        canonical: selectedNew,
        original: preservedOld,
        selected: missing,
      );

      expect(
        result.state,
        NativeReceiptsDirectoryTransactionState.selectedInstalled,
      );
      expect(result.isSafeToProceed, isFalse);
    });

    test('unknown and unsafe three-entry layouts never grant permission', () {
      final result = inspection(
        canonical: missing,
        original: missing,
        selected: selectedNew,
      );

      expect(result.state, NativeReceiptsDirectoryTransactionState.unsafeOrUnknown);
      expect(result.isSafeToProceed, isFalse);
    });

    test('symlink or special entries are never classified as valid states', () {
      const linked = NativeReceiptsDirectoryEntryEvidence(
        kind: NativeReceiptsDirectoryEntryKind.symbolicLink,
        device: 7,
        inode: 303,
      );
      final result = inspection(
        canonical: canonicalOld,
        original: missing,
        selected: linked,
      );

      expect(result.state, NativeReceiptsDirectoryTransactionState.unsafeOrUnknown);
      expect(result.isSafeToProceed, isFalse);
    });

    test('cross-filesystem or unpinned inspections fail closed', () {
      final crossFilesystem = inspection(
        canonical: canonicalOld,
        original: missing,
        selected: selectedNew,
        sameFilesystem: false,
        stagingParentDevice: 8,
      );
      final unpinned = inspection(
        canonical: canonicalOld,
        original: missing,
        selected: selectedNew,
        descriptorRelative: false,
      );

      expect(crossFilesystem.state, NativeReceiptsDirectoryTransactionState.unsafeOrUnknown);
      expect(unpinned.state, NativeReceiptsDirectoryTransactionState.unsafeOrUnknown);
      expect(crossFilesystem.isSafeToProceed, isFalse);
      expect(unpinned.isSafeToProceed, isFalse);
    });

    test('missing identity evidence and aliased directories fail closed', () {
      const noIdentity = NativeReceiptsDirectoryEntryEvidence(
        kind: NativeReceiptsDirectoryEntryKind.directory,
        device: null,
        inode: null,
      );
      final incomplete = inspection(
        canonical: noIdentity,
        original: missing,
        selected: selectedNew,
      );
      final aliased = inspection(
        canonical: canonicalOld,
        original: missing,
        selected: canonicalOld,
      );

      expect(incomplete.state, NativeReceiptsDirectoryTransactionState.unsafeOrUnknown);
      expect(aliased.state, NativeReceiptsDirectoryTransactionState.unsafeOrUnknown);
    });

    test('unsupported descriptor-relative backend is unavailable', () {
      final result = inspection(
        canonical: canonicalOld,
        original: missing,
        selected: selectedNew,
        detailCode: NativeReceiptsDirectoryTransactionFailure
            .descriptorRelativeOperationUnavailable,
      );

      expect(result.state, NativeReceiptsDirectoryTransactionState.unavailable);
      expect(result.isSafeToProceed, isFalse);
    });
  });

  test('capability contract remains design-only on both platforms', () {
    const contract = NativeReceiptsDirectoryTransactionCapabilityContract();

    expect(contract.requiredOperations.length, 6);
    expect(contract.requiresLockHeldAcrossWholeTransaction, isTrue);
    expect(contract.requiresDescriptorRelativeNoFollowInspection, isTrue);
    expect(contract.requiresAtomicNoReplaceDirectoryRename, isTrue);
    expect(contract.requiresSameFilesystem, isTrue);
    expect(contract.requiresFsyncOfEveryAffectedParentAfterEachRename, isTrue);
    expect(contract.requiresCanonicalOriginalSelectedEntries, isTrue);
    expect(contract.nativeAdapterImplemented, isFalse);
    expect(contract.androidVerified, isFalse);
    expect(contract.iosVerified, isFalse);
    expect(contract.canExecute, isFalse);
    expect(contract.canInstallReceipts, isFalse);
    expect(contract.canReplaceCanonicalDirectory, isFalse);
    expect(contract.canAppendJournal, isFalse);
    expect(contract.canRollback, isFalse);
    expect(contract.canDeleteArtifacts, isFalse);
  });
}
