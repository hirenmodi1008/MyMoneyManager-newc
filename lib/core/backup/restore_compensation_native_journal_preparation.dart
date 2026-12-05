import 'restore_compensation_fresh_reauthentication_gate.dart';
import 'restore_compensation_generation_decision_planner.dart';
import 'restore_compensation_generation_authenticator.dart';
import 'restore_compensation_native_capabilities.dart';
import 'restore_compensation_transaction_protocol.dart';

/// Result of creating and reading back a profile-bound initial journal.
/// This proves journal persistence only; it does not authorize file mutation.
class NativeJournalPreparationReport {
  const NativeJournalPreparationReport({
    required this.transactionFileName,
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.snapshotCount,
    required this.durableNativeCapabilities,
  });

  final String transactionFileName;
  final String profileId;
  final String markerPath;
  final String markerDigest;
  final int snapshotCount;
  final bool durableNativeCapabilities;

  bool get verified =>
      snapshotCount == 1 &&
      durableNativeCapabilities &&
      profileId.isNotEmpty &&
      markerPath.startsWith('/') &&
      RegExp(r'^[0-9a-f]{64}$').hasMatch(markerDigest);
}

/// Production composition for preparing a durable journal after fresh
/// re-authentication. It never invokes transaction steps or changes canonical
/// database/receipt files. A filename collision is a hard failure.
class NativeDurableJournalPreparationService {
  NativeDurableJournalPreparationService({
    RestoreCompensationNativeCapabilityProbe? capabilityProbe,
    RestoreCompensationTransactionProtocol? protocol,
  })  : _capabilityProbe = capabilityProbe ??
            RestoreCompensationNativeCapabilityProbe(),
        _protocol = protocol ?? RestoreCompensationTransactionProtocol();

  final RestoreCompensationNativeCapabilityProbe _capabilityProbe;
  final RestoreCompensationTransactionProtocol _protocol;

  Future<NativeJournalPreparationReport> prepare({
    required FreshRecoveryAuthorization authorization,
    required String transactionFileName,
  }) async {
    final capabilities = await _capabilityProbe.inspect();
    if (!capabilities.nativeBridgeAvailable ||
        !capabilities.durableFileSync ||
        !capabilities.durableDirectorySync ||
        !capabilities.nativeExclusiveLock) {
      throw StateError('Native durable journal capabilities are unavailable.');
    }
    final stagingDirectory =
        await _capabilityProbe.getStagingDirectoryPath();
    if (stagingDirectory == null || stagingDirectory.trim().isEmpty) {
      throw StateError('Native private staging directory is unavailable.');
    }

    final journal = _protocol.prepare(authorization);
    final store = NativeDurableCompensationTransactionJournalStore(
      transactionFileName: transactionFileName,
    );
    await store.createExclusive(journal);
    final snapshots = await store.readSnapshots();
    if (snapshots.length != 1 || snapshots.single.encode() != journal.encode()) {
      throw StateError(
        'Durable journal read-back did not match the prepared snapshot. Preserve the journal for manual review.',
      );
    }
    return NativeJournalPreparationReport(
      transactionFileName: transactionFileName,
      profileId: authorization.profileId.value,
      markerPath: authorization.markerPath,
      markerDigest: authorization.markerDigest,
      snapshotCount: snapshots.length,
      durableNativeCapabilities: true,
    );
  }
}


/// End-to-end review-to-journal coordinator.
///
/// The caller must supply the comparison the user reviewed and the explicit
/// choice they made. The gate rechecks the marker and authenticates both
/// candidates again immediately before preparation. A blocked authorization
/// never reaches the native journal store.
class FreshAuthorizedNativeJournalPreparationCoordinator {
  FreshAuthorizedNativeJournalPreparationCoordinator({
    required Future<String> Function(String markerPath) readCurrentMarkerDigest,
    required Future<List<CompensationGenerationAuthentication>> Function()
        authenticateCandidates,
    NativeDurableJournalPreparationService? preparationService,
    RestoreCompensationFreshReauthenticationGate? reauthenticationGate,
  })  : _preparationService =
            preparationService ?? NativeDurableJournalPreparationService(),
        _reauthenticationGate = reauthenticationGate ??
            RestoreCompensationFreshReauthenticationGate(
              readCurrentMarkerDigest: readCurrentMarkerDigest,
              authenticateCandidates: authenticateCandidates,
            );

  final NativeDurableJournalPreparationService _preparationService;
  final RestoreCompensationFreshReauthenticationGate _reauthenticationGate;

  Future<NativeJournalPreparationReport> authorizeAndPrepare({
    required RestoreCompensationGenerationComparison reviewedComparison,
    required CompensationRecoveryGenerationChoice explicitChoice,
    required String transactionFileName,
  }) async {
    final authorization = await _reauthenticationGate.authorize(
      reviewedComparison: reviewedComparison,
      explicitChoice: explicitChoice,
    );
    if (authorization.status !=
            FreshRecoveryAuthorizationStatus.authorizedForReviewOnly ||
        authorization.choice != explicitChoice ||
        authorization.selectedGeneration == null ||
        !authorization.selectedGeneration!.fullyAuthenticated) {
      throw StateError(
        'Fresh profile-bound authorization failed. No transaction journal was created.',
      );
    }
    return _preparationService.prepare(
      authorization: authorization,
      transactionFileName: transactionFileName,
    );
  }
}
