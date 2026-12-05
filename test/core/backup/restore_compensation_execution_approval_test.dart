import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_execution_approval.dart';
import 'package:my_money_manager/core/backup/restore_compensation_fresh_reauthentication_gate.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_authenticator.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_decision_planner.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  const profile = ProfileId('profile-1');
  const marker = '/private/staging/restore_compensation_profile-1_123.json';
  const digest =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

  FreshRecoveryAuthorization authorization({
    FreshRecoveryAuthorizationStatus status =
        FreshRecoveryAuthorizationStatus.authorizedForReviewOnly,
  }) =>
      FreshRecoveryAuthorization(
        status: status,
        profileId: profile,
        markerPath: marker,
        markerDigest: digest,
        choice: CompensationRecoveryGenerationChoice.liveGeneration,
        selectedGeneration: const CompensationGenerationAuthentication(
          kind: CompensationGenerationKind.liveGeneration,
          status: CompensationGenerationStatus.authenticated,
          profileId: profile,
          markerDigest: digest,
          databasePath: '/private/live.db',
          receiptDirectoryPath: '/private/receipts',
          attachmentCount: 2,
          authenticatedReceiptCount: 2,
          tableCounts: {'transactions': 3},
          summary: 'authenticated',
        ),
        summary: 'fresh',
      );

  RollbackReadinessEvidence evidence({
    bool databaseAuthenticated = true,
    bool receiptsAuthenticated = true,
    bool journalDurablyPersisted = true,
    bool stagingIsolated = true,
    String markerDigest = digest,
  }) =>
      RollbackReadinessEvidence(
        profileId: profile,
        markerPath: marker,
        markerDigest: markerDigest,
        databaseAuthenticated: databaseAuthenticated,
        receiptsAuthenticated: receiptsAuthenticated,
        databaseSha256: 'b' * 64,
        databaseLength: 4096,
        receiptManifestSha256: 'c' * 64,
        receiptCount: 2,
        journalDurablyPersisted: journalDurablyPersisted,
        stagingIsolated: stagingIsolated,
        summary: 'rollback verified',
      );

  test('approval requires exact phrase, acknowledgement and rollback evidence',
      () async {
    final gate = RestoreCompensationExecutionApprovalGate(
      verifyRollbackReadiness: (_) async => evidence(),
    );
    final result = await gate.approve(
      freshAuthorization: authorization(),
      typedConfirmation: gate.requiredPhrase(profile),
      acknowledgeIrreversibleRisk: true,
    );
    expect(result.status,
        RecoveryExecutionApprovalStatus.approvedForProtocolStart);
    expect(result.canStartTransactionProtocol, isTrue);
    expect(result.canMutateCanonicalFiles, isFalse);
    expect(result.canUnlockProfile, isFalse);
    expect(result.canDeleteRecoveryArtifacts, isFalse);
  });

  test('wrong phrase or missing acknowledgement blocks before verifier',
      () async {
    var verifierCalls = 0;
    final gate = RestoreCompensationExecutionApprovalGate(
      verifyRollbackReadiness: (_) async {
        verifierCalls++;
        return evidence();
      },
    );
    final wrongPhrase = await gate.approve(
      freshAuthorization: authorization(),
      typedConfirmation: 'APPROVE RESTORE',
      acknowledgeIrreversibleRisk: true,
    );
    final noAcknowledgement = await gate.approve(
      freshAuthorization: authorization(),
      typedConfirmation: gate.requiredPhrase(profile),
      acknowledgeIrreversibleRisk: false,
    );
    expect(wrongPhrase.status, RecoveryExecutionApprovalStatus.blocked);
    expect(noAcknowledgement.status, RecoveryExecutionApprovalStatus.blocked);
    expect(verifierCalls, 0);
  });

  test('incomplete rollback evidence blocks approval', () async {
    final gate = RestoreCompensationExecutionApprovalGate(
      verifyRollbackReadiness: (_) async => evidence(
        receiptsAuthenticated: false,
      ),
    );
    final result = await gate.approve(
      freshAuthorization: authorization(),
      typedConfirmation: gate.requiredPhrase(profile),
      acknowledgeIrreversibleRisk: true,
    );
    expect(result.status, RecoveryExecutionApprovalStatus.blocked);
    expect(result.canStartTransactionProtocol, isFalse);
  });

  test('marker or profile mismatch blocks approval', () async {
    final gate = RestoreCompensationExecutionApprovalGate(
      verifyRollbackReadiness: (_) async => evidence(markerDigest: 'd' * 64),
    );
    final result = await gate.approve(
      freshAuthorization: authorization(),
      typedConfirmation: gate.requiredPhrase(profile),
      acknowledgeIrreversibleRisk: true,
    );
    expect(result.status, RecoveryExecutionApprovalStatus.blocked);
    expect(result.rollbackEvidence, isNull);
  });

  test('blocked fresh authentication cannot be approved', () async {
    var verifierCalls = 0;
    final gate = RestoreCompensationExecutionApprovalGate(
      verifyRollbackReadiness: (_) async {
        verifierCalls++;
        return evidence();
      },
    );
    final result = await gate.approve(
      freshAuthorization: authorization(
        status: FreshRecoveryAuthorizationStatus.blocked,
      ),
      typedConfirmation: gate.requiredPhrase(profile),
      acknowledgeIrreversibleRisk: true,
    );
    expect(result.status, RecoveryExecutionApprovalStatus.blocked);
    expect(verifierCalls, 0);
  });

  test('verifier exception fails closed', () async {
    final gate = RestoreCompensationExecutionApprovalGate(
      verifyRollbackReadiness: (_) async =>
          throw StateError('storage unavailable'),
    );
    final result = await gate.approve(
      freshAuthorization: authorization(),
      typedConfirmation: gate.requiredPhrase(profile),
      acknowledgeIrreversibleRisk: true,
    );
    expect(result.status, RecoveryExecutionApprovalStatus.blocked);
  });
}
