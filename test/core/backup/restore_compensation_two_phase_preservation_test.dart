import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_decision_planner.dart';
import 'package:my_money_manager/core/backup/restore_compensation_transaction_preflight.dart';
import 'package:my_money_manager/core/backup/restore_compensation_two_phase_preservation.dart';

void main() {
  CompensationArtifactFingerprint fingerprint(String prefix) =>
      CompensationArtifactFingerprint(
        databasePath: '/app/$prefix.db',
        databaseLength: 10,
        databaseSha256: 'a' * 64,
        receiptDirectoryPath: '/app/$prefix-receipts',
        receiptFileCount: 1,
        receiptTotalBytes: 20,
        receiptManifestSha256: 'b' * 64,
      );

  RestoreCompensationTransactionPreflightReport report() =>
      RestoreCompensationTransactionPreflightReport(
        verified: true,
        profileId: 'profile_1',
        markerPath: '/tmp/marker',
        markerDigest: 'c' * 64,
        choice: CompensationRecoveryGenerationChoice.liveGeneration,
        transactionFileName: 'recovery_1.txn.jsonl',
        journalSnapshotCount: 1,
        liveFingerprint: fingerprint('live'),
        preservedFingerprint: fingerprint('preserved'),
        summary: 'verified',
      );

  test('phase one creates a stable profile-bound plan digest', () async {
    final builder = RestoreCompensationPreservationPlanBuilder();
    final first = await builder.build(preflight: report());
    final second = await builder.build(preflight: report());
    expect(first.planSha256, hasLength(64));
    expect(first.planSha256, second.planSha256);
    expect(first.profileId.value, 'profile_1');
  });

  test('phase two requires exact phrase, closed session and matching preflight',
      () async {
    final plan = await RestoreCompensationPreservationPlanBuilder()
        .build(preflight: report());
    final gate = RestoreCompensationTwoPhasePreservationGate();
    final approved = await gate.authorize(
      plan: plan,
      typedConfirmation: gate.requiredPhrase(plan),
      acknowledgeIrreversibleRisk: true,
      isDatabaseSessionClosed: () async => true,
      revalidatePreflight: () async => report(),
      readCurrentMarkerDigest: () async => 'c' * 64,
    );
    expect(approved.canBeginPreservation, isTrue);
    expect(approved.canInstallSelectedGeneration, isFalse);
    expect(approved.canUnlockProfile, isFalse);
    expect(approved.canDeleteArtifacts, isFalse);
  });

  test('phase two blocks an open session or changed fingerprint', () async {
    final plan = await RestoreCompensationPreservationPlanBuilder()
        .build(preflight: report());
    final changed = report();
    final gate = RestoreCompensationTwoPhasePreservationGate();
    final openSession = await gate.authorize(
      plan: plan,
      typedConfirmation: gate.requiredPhrase(plan),
      acknowledgeIrreversibleRisk: true,
      isDatabaseSessionClosed: () async => false,
      revalidatePreflight: () async => report(),
      readCurrentMarkerDigest: () async => 'c' * 64,
    );
    final changedFingerprint = await gate.authorize(
      plan: plan,
      typedConfirmation: gate.requiredPhrase(plan),
      acknowledgeIrreversibleRisk: true,
      isDatabaseSessionClosed: () async => true,
      revalidatePreflight: () async =>
          RestoreCompensationTransactionPreflightReport(
        verified: true,
        profileId: changed.profileId,
        markerPath: changed.markerPath,
        markerDigest: changed.markerDigest,
        choice: changed.choice,
        transactionFileName: changed.transactionFileName,
        journalSnapshotCount: 1,
        liveFingerprint: fingerprint('changed'),
        preservedFingerprint: changed.preservedFingerprint,
        summary: 'changed',
      ),
      readCurrentMarkerDigest: () async => 'c' * 64,
    );
    expect(openSession.canBeginPreservation, isFalse);
    expect(changedFingerprint.canBeginPreservation, isFalse);
  });
}
