import '../profiles/profile_id.dart';
import 'restore_compensation_generation_authenticator.dart';
import 'restore_compensation_generation_decision_planner.dart';
import 'restore_compensation_preserved_recovery_readiness_reconciler.dart';
import 'restore_compensation_transaction_preflight.dart';
import 'restore_compensation_transaction_protocol.dart';
import 'restore_compensation_two_phase_preservation.dart';

enum SelectedGenerationInstallationGateStatus {
  approvedForProtocolPreparation,
  blocked,
}

/// Fresh evidence collected after the database session is confirmed closed.
/// The caller must obtain this evidence by re-authenticating the selected pair
/// and re-running preserved-recovery readiness checks.
class SelectedGenerationInstallationFreshEvidence {
  const SelectedGenerationInstallationFreshEvidence({
    required this.readiness,
    required this.selectedGeneration,
    required this.selectedFingerprint,
  });

  final PreservedRecoveryReadinessReport readiness;
  final CompensationGenerationAuthentication selectedGeneration;
  final CompensationArtifactFingerprint selectedFingerprint;
}

/// Narrow approval receipt. It permits preparation of a separately reviewed
/// installation protocol only. It does not grant a file mutation capability.
class SelectedGenerationInstallationAuthorization {
  const SelectedGenerationInstallationAuthorization({
    required this.status,
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.choice,
    required this.planSha256,
    required this.approvedPhrase,
    required this.summary,
  });

  final SelectedGenerationInstallationGateStatus status;
  final ProfileId profileId;
  final String markerPath;
  final String markerDigest;
  final CompensationRecoveryGenerationChoice? choice;
  final String planSha256;
  final String? approvedPhrase;
  final String summary;

  bool get canPrepareInstallationProtocol =>
      status ==
      SelectedGenerationInstallationGateStatus.approvedForProtocolPreparation;
  bool get canInstallSelectedGeneration => false;
  bool get canMutateCanonicalFiles => false;
  bool get canRollbackAutomatically => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Final fail-closed gate before a future selected-generation installation
/// protocol may even be prepared.
///
/// Requirements:
/// - authenticated preservation/readiness evidence for the same plan,
/// - exact selected generation matching the user's prior explicit choice,
/// - fresh reauthentication and exact fingerprint equality,
/// - closed database session,
/// - profile-bound typed phrase and explicit irreversible-risk acknowledgement.
///
/// This gate performs no filesystem mutation and does not itself install data.
class RestoreCompensationSelectedGenerationInstallationGate {
  String requiredPhrase(ProfileId profileId) =>
      'INSTALL SELECTED GENERATION ${profileId.value}';

  Future<SelectedGenerationInstallationAuthorization> authorize({
    required RestoreCompensationPreservationPlan plan,
    required PreservedRecoveryReadinessReport readiness,
    required CompensationGenerationAuthentication selectedGeneration,
    required String typedConfirmation,
    required bool acknowledgeIrreversibleRisk,
    required Future<bool> Function() isDatabaseSessionClosed,
    required Future<SelectedGenerationInstallationFreshEvidence> Function()
        revalidateSelectedGeneration,
  }) async {
    if (!_validPlan(plan) ||
        !_validReadiness(plan, readiness) ||
        !_matchesChoice(plan, selectedGeneration) ||
        !selectedGeneration.fullyAuthenticated) {
      return _blocked(plan,
          'Initial preservation, readiness, or selected-generation evidence is incomplete.');
    }

    final phrase = requiredPhrase(plan.profileId);
    if (typedConfirmation != phrase || !acknowledgeIrreversibleRisk) {
      return _blocked(plan,
          'The exact profile-bound confirmation phrase and irreversible-risk acknowledgement are required.');
    }

    try {
      if (!await isDatabaseSessionClosed()) {
        return _blocked(
            plan, 'The profile database session is not confirmed closed.');
      }

      final fresh = await revalidateSelectedGeneration();
      if (!_validReadiness(plan, fresh.readiness) ||
          !_matchesChoice(plan, fresh.selectedGeneration) ||
          !fresh.selectedGeneration.fullyAuthenticated ||
          !_sameFingerprint(
            _expectedFingerprint(plan),
            fresh.selectedFingerprint,
          ) ||
          !_matchesAuthenticationPath(
            fresh.selectedGeneration,
            fresh.selectedFingerprint,
          )) {
        return _blocked(plan,
            'Fresh selected-generation authentication or fingerprint comparison failed.');
      }

      return SelectedGenerationInstallationAuthorization(
        status: SelectedGenerationInstallationGateStatus
            .approvedForProtocolPreparation,
        profileId: plan.profileId,
        markerPath: plan.markerPath,
        markerDigest: plan.markerDigest,
        choice: plan.choice,
        planSha256: plan.planSha256,
        approvedPhrase: phrase,
        summary:
            'Explicit selection, fresh authentication, preservation readiness, closed-session check, and risk acknowledgement passed. This receipt permits preparation of a separate installation protocol only. No canonical file was changed, installed, rolled back, unlocked, or deleted.',
      );
    } catch (_) {
      return _blocked(plan, 'Fresh selected-generation checks failed closed.');
    }
  }

  bool _validPlan(RestoreCompensationPreservationPlan plan) =>
      RegExp(r'^[0-9a-f]{64}$').hasMatch(plan.planSha256) &&
      RegExp(r'^[0-9a-f]{64}$').hasMatch(plan.markerDigest) &&
      plan.markerPath.trim().isNotEmpty &&
      plan.transactionFileName.trim().isNotEmpty;

  bool _validReadiness(
    RestoreCompensationPreservationPlan plan,
    PreservedRecoveryReadinessReport report,
  ) =>
      report.status ==
          PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated &&
      report.profileId == plan.profileId.value &&
      report.transactionFileName == plan.transactionFileName &&
      report.planSha256 == plan.planSha256 &&
      report.journalPhase ==
          CompensationTransactionPhase.liveReceiptsPreserved &&
      report.journalSnapshotCount == 5;

  bool _matchesChoice(
    RestoreCompensationPreservationPlan plan,
    CompensationGenerationAuthentication candidate,
  ) {
    final expectedKind = switch (plan.choice) {
      CompensationRecoveryGenerationChoice.liveGeneration =>
        CompensationGenerationKind.liveGeneration,
      CompensationRecoveryGenerationChoice.preservedCurrentGeneration =>
        CompensationGenerationKind.preservedCurrentGeneration,
    };
    return candidate.kind == expectedKind &&
        candidate.profileId == plan.profileId &&
        candidate.markerDigest == plan.markerDigest;
  }

  CompensationArtifactFingerprint _expectedFingerprint(
    RestoreCompensationPreservationPlan plan,
  ) =>
      switch (plan.choice) {
        CompensationRecoveryGenerationChoice.liveGeneration =>
          plan.liveFingerprint,
        CompensationRecoveryGenerationChoice.preservedCurrentGeneration =>
          plan.preservedFingerprint,
      };

  bool _matchesAuthenticationPath(
    CompensationGenerationAuthentication authentication,
    CompensationArtifactFingerprint fingerprint,
  ) =>
      authentication.databasePath == fingerprint.databasePath &&
      authentication.receiptDirectoryPath == fingerprint.receiptDirectoryPath;

  bool _sameFingerprint(
    CompensationArtifactFingerprint a,
    CompensationArtifactFingerprint b,
  ) =>
      a.databasePath == b.databasePath &&
      a.databaseLength == b.databaseLength &&
      a.databaseSha256 == b.databaseSha256 &&
      a.receiptDirectoryPath == b.receiptDirectoryPath &&
      a.receiptFileCount == b.receiptFileCount &&
      a.receiptTotalBytes == b.receiptTotalBytes &&
      a.receiptManifestSha256 == b.receiptManifestSha256;

  SelectedGenerationInstallationAuthorization _blocked(
    RestoreCompensationPreservationPlan plan,
    String reason,
  ) =>
      SelectedGenerationInstallationAuthorization(
        status: SelectedGenerationInstallationGateStatus.blocked,
        profileId: plan.profileId,
        markerPath: plan.markerPath,
        markerDigest: plan.markerDigest,
        choice: null,
        planSha256: plan.planSha256,
        approvedPhrase: null,
        summary: '$reason No installation protocol preparation was authorized.',
      );
}
