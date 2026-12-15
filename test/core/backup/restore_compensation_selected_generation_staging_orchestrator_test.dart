import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_canonical_profile_path_resolver.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_decision_planner.dart';
import 'package:my_money_manager/core/backup/restore_compensation_native_capabilities.dart';
import 'package:my_money_manager/core/backup/restore_compensation_preserved_recovery_readiness_reconciler.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_generation_installation_protocol.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_generation_staging_orchestrator.dart';
import 'package:my_money_manager/core/backup/restore_compensation_transaction_preflight.dart';
import 'package:my_money_manager/core/backup/restore_compensation_transaction_protocol.dart';
import 'package:my_money_manager/core/database/sqlcipher_profile_database_factory.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rejects mismatched readiness before native staging is contacted',
      () async {
    const channel = MethodChannel('test/selected_generation_orchestrator');
    var nativeCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      nativeCalls++;
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    const profileId = ProfileId('profile-id');
    const fingerprint = CompensationArtifactFingerprint(
      databasePath: '/tmp/selected.db',
      databaseLength: 12,
      databaseSha256:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      receiptDirectoryPath: '/tmp/selected_receipts',
      receiptFileCount: 0,
      receiptTotalBytes: 0,
      receiptManifestSha256:
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
    );
    const plan = SelectedGenerationInstallationTransactionPlan(
      profileId: profileId,
      markerPath: '/tmp/recovery.marker',
      markerDigest:
          'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
      transactionFileName: 'recovery_1.txn.jsonl',
      preservationPlanSha256:
          'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
      transactionPlanSha256:
          'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee',
      choice: CompensationRecoveryGenerationChoice.liveGeneration,
      sourceDatabasePath: '/tmp/selected.db',
      sourceReceiptDirectoryPath: '/tmp/selected_receipts',
      sourceFingerprint: fingerprint,
      journalSnapshotCount: 5,
      steps: [
        SelectedGenerationInstallationStep(
          operation: CompensationTransactionOperation.installSelectedReceipts,
          target: SelectedGenerationInstallationTarget.profileReceiptDirectory,
          description: 'Receipt staging test',
        ),
      ],
      summary: 'Test-only immutable plan.',
    );
    const blockedReadiness = PreservedRecoveryReadinessReport(
      status: PreservedRecoveryReadinessStatus.blocked,
      profileId: 'profile-id',
      transactionFileName: 'recovery_1.txn.jsonl',
      planSha256:
          'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
      databaseSha256:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      receiptsBundleSha256:
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      receiptManifestSha256:
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      journalPhase: CompensationTransactionPhase.liveReceiptsPreserved,
      journalSnapshotCount: 5,
      reasons: ['Test readiness is deliberately blocked.'],
    );

    final orchestrator =
        RestoreCompensationSelectedGenerationStagingOrchestrator(
      nativeProbe: RestoreCompensationNativeCapabilityProbe(channel: channel),
      pathResolver: RestoreCompensationCanonicalProfilePathResolver(
        databaseFactory: SqlCipherProfileDatabaseFactory(),
      ),
    );

    await expectLater(
      orchestrator.stageAndBind(
        plan: plan,
        readiness: blockedReadiness,
        journalSnapshots: const [],
        selectedDatabase: File('/tmp/selected.db'),
        selectedReceiptDirectory: Directory('/tmp/selected_receipts'),
        stagingToken: 'test_token',
      ),
      throwsA(isA<StateError>()),
    );
    expect(nativeCalls, 0);
  });
}
