import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_descriptor_relative_receipts_inspection_contract.dart';

ReceiptsDescriptorRelativeEntryEvidence _directoryEvidence(
    String name, int inode) {
  const parent = ReceiptsDirectoryObjectIdentity(
    deviceId: 10,
    inode: 100,
    entryKind: ReceiptsInspectionEntryKind.directory,
  );
  return ReceiptsDescriptorRelativeEntryEvidence(
    name: name,
    kind: ReceiptsInspectionEntryKind.directory,
    identity: ReceiptsDirectoryObjectIdentity(
      deviceId: 10,
      inode: inode,
      entryKind: ReceiptsInspectionEntryKind.directory,
    ),
    parentDescriptorIdentity: parent,
    openedWithNoFollow: true,
    inspectedRelativeToPinnedParent: true,
  );
}

void main() {
  test('directory evidence requires no-follow descriptor-relative inspection',
      () {
    final good = _directoryEvidence('receipts', 101);
    expect(good.isVerifiedRealDirectory, isTrue);

    final pathBasedOnly = ReceiptsDescriptorRelativeEntryEvidence(
      name: 'receipts',
      kind: ReceiptsInspectionEntryKind.directory,
      identity: const ReceiptsDirectoryObjectIdentity(
        deviceId: 10,
        inode: 101,
        entryKind: ReceiptsInspectionEntryKind.directory,
      ),
      parentDescriptorIdentity: const ReceiptsDirectoryObjectIdentity(
        deviceId: 10,
        inode: 100,
        entryKind: ReceiptsInspectionEntryKind.directory,
      ),
      openedWithNoFollow: false,
      inspectedRelativeToPinnedParent: false,
    );
    expect(pathBasedOnly.isVerifiedRealDirectory, isFalse);
  });

  test('inspection only verifies when every root is pinned and same filesystem',
      () {
    final report = ReceiptsDescriptorRelativeInspectionReport(
      profileId: '123e4567-e89b-42d3-a456-426614174000',
      transactionId: 'txn_123',
      canonicalProfileRoot: _directoryEvidence('profile', 100),
      canonicalReceiptsDirectory: _directoryEvidence('receipts', 101),
      stagingRoot: _directoryEvidence('staging', 102),
      selectedReceiptsDirectory: _directoryEvidence('selected', 103),
      sameFilesystem: true,
      descriptorRelativeTraversal: true,
      allComponentsNoFollow: true,
      revalidatedDescriptorIdentity: true,
      failure: null,
    );

    expect(report.isReadOnly, isTrue);
    expect(report.inspectionVerified, isTrue);
    expect(report.canExecuteDirectoryTransaction, isFalse);
    expect(report.mayMutateFilesystem, isFalse);
    expect(report.mayAppendJournal, isFalse);
    expect(report.mayRetryAutomatically, isFalse);
    expect(report.mayDeleteAutomatically, isFalse);
  });

  test('cross-filesystem or failed descriptor checks fail closed', () {
    final report = ReceiptsDescriptorRelativeInspectionReport(
      profileId: '123e4567-e89b-42d3-a456-426614174000',
      transactionId: 'txn_123',
      canonicalProfileRoot: _directoryEvidence('profile', 100),
      canonicalReceiptsDirectory: _directoryEvidence('receipts', 101),
      stagingRoot: _directoryEvidence('staging', 102),
      selectedReceiptsDirectory: _directoryEvidence('selected', 103),
      sameFilesystem: false,
      descriptorRelativeTraversal: true,
      allComponentsNoFollow: true,
      revalidatedDescriptorIdentity: true,
      failure: ReceiptsInspectionFailure.filesystemMismatch,
    );

    expect(report.inspectionVerified, isFalse);
    expect(report.canExecuteDirectoryTransaction, isFalse);
  });

  test('contract rejects arbitrary paths and remains unimplemented', () {
    const contract = ReceiptsDescriptorRelativeInspectionContract();

    expect(contract.acceptsArbitraryAbsolutePaths, isFalse);
    expect(contract.requiresNoFollowForEveryComponent, isTrue);
    expect(contract.requiresDescriptorIdentityRevalidation, isTrue);
    expect(contract.requiresSameFilesystemIdentity, isTrue);
    expect(contract.nativeImplementationPresent, isFalse);
    expect(contract.androidVerified, isFalse);
    expect(contract.iosVerified, isFalse);
    expect(contract.canExecute, isFalse);
    expect(contract.requiredNativePrimitives.length, 8);
  });
}
