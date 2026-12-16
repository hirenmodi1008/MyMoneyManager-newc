import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_native_receipts_directory_platform_audit.dart';

void main() {
  test(
      'Android source now contains a lock-held no-replace directory transaction adapter',
      () {
    const audit = RestoreCompensationNativeReceiptsDirectoryPlatformAudit();
    final review = audit.android;

    expect(review.platform, ReceiptsDirectoryPlatform.android);
    expect(review.hasNativeBridge, isTrue);
    expect(review.hasDurableFileSync, isTrue);
    expect(review.hasDurableDirectorySync, isTrue);
    expect(review.hasJournalScopedLock, isTrue);
    expect(review.hasNoReplaceRegularFilePromotion, isTrue);
    expect(review.hasAtomicNoReplaceRegularFileRename, isFalse);
    expect(review.hasWholeDirectoryTransactionLock, isTrue);
    expect(review.hasNoReplaceDirectoryPromotion, isTrue);
    expect(review.hasDescriptorRelativeNoFollowTraversal, isTrue);
    expect(review.hasSameFilesystemIdentityCheck, isTrue);
    expect(review.hasInterruptedDirectoryTransactionInspection, isTrue);
    expect(review.directoryTransactionReady, isTrue);
    expect(audit.androidAdapterCompiledAndDeviceVerified, isFalse);
    expect(review.canExecuteReceiptsInstallation, isFalse);
  });

  test(
      'iOS source now contains a lock-held no-replace directory transaction adapter',
      () {
    const audit = RestoreCompensationNativeReceiptsDirectoryPlatformAudit();
    final review = audit.ios;

    expect(review.platform, ReceiptsDirectoryPlatform.ios);
    expect(review.hasNativeBridge, isTrue);
    expect(review.hasDurableFileSync, isTrue);
    expect(review.hasDurableDirectorySync, isTrue);
    expect(review.hasJournalScopedLock, isTrue);
    expect(review.hasNoReplaceRegularFilePromotion, isTrue);
    expect(review.hasAtomicNoReplaceRegularFileRename, isTrue);
    expect(review.hasWholeDirectoryTransactionLock, isTrue);
    expect(review.hasNoReplaceDirectoryPromotion, isTrue);
    expect(review.hasDescriptorRelativeNoFollowTraversal, isTrue);
    expect(review.hasSameFilesystemIdentityCheck, isTrue);
    expect(review.hasInterruptedDirectoryTransactionInspection, isTrue);
    expect(review.directoryTransactionReady, isTrue);
    expect(audit.iosAdapterCompiledAndDeviceVerified, isFalse);
    expect(review.canExecuteReceiptsInstallation, isFalse);
  });

  test('neither platform nor combined audit grants installation execution', () {
    const audit = RestoreCompensationNativeReceiptsDirectoryPlatformAudit();

    expect(audit.bothPlatformsReady, isFalse);
    expect(audit.androidAdapterCompiledAndDeviceVerified, isFalse);
    expect(audit.iosAdapterCompiledAndDeviceVerified, isFalse);
    expect(audit.bothPlatformsRuntimeVerified, isFalse);
    expect(audit.canExecuteReceiptsInstallation, isFalse);
  });
}
