import '../profiles/profile_id.dart';
import 'restore_compensation_fresh_reauthentication_gate.dart';
import 'restore_compensation_generation_decision_planner.dart';

/// Evidence returned by a platform-backed verifier after it has inspected the
/// rollback database, receipt tree, transaction journal and staging location.
class RollbackReadinessEvidence {
  const RollbackReadinessEvidence({
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.databaseAuthenticated,
    required this.receiptsAuthenticated,
    required this.databaseSha256,
    required this.databaseLength,
    required this.receiptManifestSha256,
    required this.receiptCount,
    required this.journalDurablyPersisted,
    required this.stagingIsolated,
    required this.summary,
  });

  final ProfileId profileId;
  final String markerPath;
  final String markerDigest;
  final bool databaseAuthenticated;
  final bool receiptsAuthenticated;
  final String databaseSha256;
  final int databaseLength;
  final String receiptManifestSha256;
  final int receiptCount;
  final bool journalDurablyPersisted;
  final bool stagingIsolated;
  final String summary;

  bool get complete =>
      databaseAuthenticated &&
      receiptsAuthenticated &&
      RegExp(r'^[0-9a-f]{64}$').hasMatch(databaseSha256) &&
      databaseLength > 0 &&
      RegExp(r'^[0-9a-f]{64}$').hasMatch(receiptManifestSha256) &&
      receiptCount >= 0 &&
      journalDurablyPersisted &&
      stagingIsolated;
}

enum RecoveryExecutionApprovalStatus {
  approvedForProtocolStart,
  blocked,
}

/// A narrowly scoped approval receipt. It can start the separately reviewed
/// transaction protocol, but it is not a raw filesystem mutation capability.
class RecoveryExecutionApproval {
  const RecoveryExecutionApproval({
    required this.status,
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.choice,
    required this.rollbackEvidence,
    required this.approvedPhrase,
    required this.summary,
  });

  final RecoveryExecutionApprovalStatus status;
  final ProfileId profileId;
  final String markerPath;
  final String markerDigest;
  final CompensationRecoveryGenerationChoice? choice;
  final RollbackReadinessEvidence? rollbackEvidence;
  final String? approvedPhrase;
  final String summary;

  bool get canStartTransactionProtocol =>
      status == RecoveryExecutionApprovalStatus.approvedForProtocolStart;
  bool get canMutateCanonicalFiles => false;
  bool get canUnlockProfile => false;
  bool get canDeleteRecoveryArtifacts => false;
}

class RestoreCompensationExecutionApprovalGate {
  RestoreCompensationExecutionApprovalGate({
    required Future<RollbackReadinessEvidence> Function(
      FreshRecoveryAuthorization authorization,
    ) verifyRollbackReadiness,
  }) : _verifyRollbackReadiness = verifyRollbackReadiness;

  final Future<RollbackReadinessEvidence> Function(
    FreshRecoveryAuthorization authorization,
  ) _verifyRollbackReadiness;

  String requiredPhrase(ProfileId profileId) =>
      'APPROVE RESTORE ${profileId.value}';

  Future<RecoveryExecutionApproval> approve({
    required FreshRecoveryAuthorization freshAuthorization,
    required String typedConfirmation,
    required bool acknowledgeIrreversibleRisk,
  }) async {
    final choice = freshAuthorization.choice;
    if (freshAuthorization.status !=
            FreshRecoveryAuthorizationStatus.authorizedForReviewOnly ||
        choice == null ||
        freshAuthorization.selectedGeneration == null ||
        !freshAuthorization.selectedGeneration!.fullyAuthenticated) {
      return _blocked(freshAuthorization, 'Fresh authentication is not valid.');
    }

    final expectedPhrase = requiredPhrase(freshAuthorization.profileId);
    if (typedConfirmation != expectedPhrase || !acknowledgeIrreversibleRisk) {
      return _blocked(
        freshAuthorization,
        'The exact profile-bound confirmation phrase and risk acknowledgement are required.',
      );
    }

    late final RollbackReadinessEvidence evidence;
    try {
      evidence = await _verifyRollbackReadiness(freshAuthorization);
    } catch (_) {
      return _blocked(
        freshAuthorization,
        'Rollback readiness could not be verified. No execution approval was issued.',
      );
    }

    if (!evidence.complete ||
        evidence.profileId != freshAuthorization.profileId ||
        evidence.markerPath != freshAuthorization.markerPath ||
        evidence.markerDigest != freshAuthorization.markerDigest) {
      return _blocked(
        freshAuthorization,
        'Rollback evidence is incomplete or bound to another profile or marker.',
      );
    }

    return RecoveryExecutionApproval(
      status: RecoveryExecutionApprovalStatus.approvedForProtocolStart,
      profileId: freshAuthorization.profileId,
      markerPath: freshAuthorization.markerPath,
      markerDigest: freshAuthorization.markerDigest,
      choice: choice,
      rollbackEvidence: evidence,
      approvedPhrase: expectedPhrase,
      summary:
          'Explicit profile-bound approval and rollback-readiness evidence passed. This approval permits starting the separate transaction protocol only. Canonical file mutation, profile unlock, and artifact cleanup remain disabled.',
    );
  }

  RecoveryExecutionApproval _blocked(
    FreshRecoveryAuthorization authorization,
    String summary,
  ) =>
      RecoveryExecutionApproval(
        status: RecoveryExecutionApprovalStatus.blocked,
        profileId: authorization.profileId,
        markerPath: authorization.markerPath,
        markerDigest: authorization.markerDigest,
        choice: null,
        rollbackEvidence: null,
        approvedPhrase: null,
        summary: summary,
      );
}
