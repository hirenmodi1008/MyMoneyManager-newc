/// Fail-closed Android backend gate for descriptor-relative receipt inspection.
///
/// The current Android bridge uses android.system.Os path-based APIs. The
/// public Os API surface does not expose openat/fstatat, so a JNI/NDK backend
/// is required before this capability can be advertised.
enum AndroidDescriptorRelativeBackendState {
  notIntegrated,
  nativeLibraryUnavailable,
  primitiveUnavailable,
  ready,
}

class AndroidDescriptorRelativeBackendCapability {
  const AndroidDescriptorRelativeBackendCapability({
    required this.state,
    required this.openAtAvailable,
    required this.statAtAvailable,
    required this.noFollowTraversalAvailable,
    required this.descriptorIdentityRevalidationAvailable,
    required this.sameFilesystemCheckAvailable,
  });

  final AndroidDescriptorRelativeBackendState state;
  final bool openAtAvailable;
  final bool statAtAvailable;
  final bool noFollowTraversalAvailable;
  final bool descriptorIdentityRevalidationAvailable;
  final bool sameFilesystemCheckAvailable;

  /// Safe default until a native probe is implemented and independently
  /// verified on supported Android API levels.
  static const unsupported = AndroidDescriptorRelativeBackendCapability(
    state: AndroidDescriptorRelativeBackendState.notIntegrated,
    openAtAvailable: false,
    statAtAvailable: false,
    noFollowTraversalAvailable: false,
    descriptorIdentityRevalidationAvailable: false,
    sameFilesystemCheckAvailable: false,
  );

  bool get canInspectDescriptorRelative =>
      state == AndroidDescriptorRelativeBackendState.ready &&
      openAtAvailable &&
      statAtAvailable &&
      noFollowTraversalAvailable &&
      descriptorIdentityRevalidationAvailable &&
      sameFilesystemCheckAvailable;

  bool get canExecuteReceiptsDirectoryTransaction => false;
  bool get mayFallbackToPathBasedInspection => false;
  bool get mayMutateFilesystem => false;
}
