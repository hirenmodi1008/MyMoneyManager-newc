import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_android_descriptor_relative_backend.dart';

void main() {
  test('default Android backend is not integrated and fails closed', () {
    const capability = AndroidDescriptorRelativeBackendCapability.unsupported;

    expect(
        capability.state, AndroidDescriptorRelativeBackendState.notIntegrated);
    expect(capability.openAtAvailable, isFalse);
    expect(capability.statAtAvailable, isFalse);
    expect(capability.noFollowTraversalAvailable, isFalse);
    expect(capability.descriptorIdentityRevalidationAvailable, isFalse);
    expect(capability.sameFilesystemCheckAvailable, isFalse);
    expect(capability.canInspectDescriptorRelative, isFalse);
    expect(capability.canExecuteReceiptsDirectoryTransaction, isFalse);
    expect(capability.mayFallbackToPathBasedInspection, isFalse);
    expect(capability.mayMutateFilesystem, isFalse);
  });

  test('partial native support never enables descriptor-relative inspection',
      () {
    const capability = AndroidDescriptorRelativeBackendCapability(
      state: AndroidDescriptorRelativeBackendState.ready,
      openAtAvailable: true,
      statAtAvailable: true,
      noFollowTraversalAvailable: true,
      descriptorIdentityRevalidationAvailable: true,
      sameFilesystemCheckAvailable: false,
    );

    expect(capability.canInspectDescriptorRelative, isFalse);
    expect(capability.canExecuteReceiptsDirectoryTransaction, isFalse);
  });

  test('all inspection evidence still cannot enable mutation in this milestone',
      () {
    const capability = AndroidDescriptorRelativeBackendCapability(
      state: AndroidDescriptorRelativeBackendState.ready,
      openAtAvailable: true,
      statAtAvailable: true,
      noFollowTraversalAvailable: true,
      descriptorIdentityRevalidationAvailable: true,
      sameFilesystemCheckAvailable: true,
    );

    expect(capability.canInspectDescriptorRelative, isTrue);
    expect(capability.canExecuteReceiptsDirectoryTransaction, isFalse);
    expect(capability.mayMutateFilesystem, isFalse);
  });
}
