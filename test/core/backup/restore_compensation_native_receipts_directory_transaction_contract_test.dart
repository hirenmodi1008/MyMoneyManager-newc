import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_native_receipts_directory_transaction_contract.dart';

void main() {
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
    test('unsafe states never permit retry, delete, or overwrite', () {
      const inspection = NativeReceiptsDirectoryTransactionInspection(
        state: NativeReceiptsDirectoryTransactionState.unsafeOrUnknown,
        originalEntryKind: NativeReceiptsDirectoryEntryKind.unknown,
        selectedEntryKind: NativeReceiptsDirectoryEntryKind.unknown,
        sameFilesystem: false,
        descriptorRelativeNoFollowInspection: false,
        detailCode: NativeReceiptsDirectoryTransactionFailure.stateUnavailable,
      );

      expect(inspection.isReadOnly, isTrue);
      expect(inspection.mayRetryAutomatically, isFalse);
      expect(inspection.mayDeleteAutomatically, isFalse);
      expect(inspection.mayOverwriteAutomatically, isFalse);
      expect(inspection.isSafeToProceed, isFalse);
    });

    test('only a verified original-only same-filesystem state is eligible', () {
      const inspection = NativeReceiptsDirectoryTransactionInspection(
        state: NativeReceiptsDirectoryTransactionState.originalOnly,
        originalEntryKind: NativeReceiptsDirectoryEntryKind.directory,
        selectedEntryKind: NativeReceiptsDirectoryEntryKind.directory,
        sameFilesystem: true,
        descriptorRelativeNoFollowInspection: true,
        detailCode: null,
      );

      expect(inspection.isSafeToProceed, isTrue);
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
