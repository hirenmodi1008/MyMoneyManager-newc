import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/backup/restore_compensation_fresh_reauthentication_gate.dart';
import '../../../lib/core/backup/restore_compensation_generation_authenticator.dart';
import '../../../lib/core/backup/restore_compensation_generation_decision_planner.dart';
import '../../../lib/core/backup/restore_compensation_native_journal_preparation.dart';
import '../../../lib/core/backup/restore_compensation_transaction_preflight.dart';
import '../../../lib/core/backup/restore_compensation_transaction_protocol.dart';
import '../../../lib/core/profiles/profile_id.dart';

void main() {
  late Directory temp;
  late Directory stage;
  late Directory receiptsLive;
  late Directory receiptsPreserved;
  late File liveDb;
  late File preservedDb;
  late File marker;
  late String digest;
  const profile = ProfileId('preflight-profile');
  const choice = CompensationRecoveryGenerationChoice.liveGeneration;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('restore_preflight_test_');
    stage = Directory('${temp.path}/native_stage');
    receiptsLive = Directory('${temp.path}/live_receipts');
    receiptsPreserved = Directory('${temp.path}/preserved_receipts');
    await stage.create();
    await receiptsLive.create();
    await receiptsPreserved.create();
    liveDb = File('${temp.path}/live.db');
    preservedDb = File('${temp.path}/preserved.db');
    await liveDb.writeAsString('live-db');
    await preservedDb.writeAsString('preserved-db');
    await File('${receiptsLive.path}/a.bin').writeAsBytes([1, 2, 3]);
    await File('${receiptsPreserved.path}/b.bin').writeAsBytes([4, 5, 6]);
    marker = File('${temp.path}/compensation.json');
    await marker.writeAsString('trusted-marker-fixture');
    digest = (await Sha256().hash(await marker.readAsBytes()))
        .bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  CompensationGenerationAuthentication candidate(
    CompensationGenerationKind kind,
    String db,
    String receipts,
  ) =>
      CompensationGenerationAuthentication(
        kind: kind,
        status: CompensationGenerationStatus.authenticated,
        profileId: profile,
        markerDigest: digest,
        databasePath: db,
        receiptDirectoryPath: receipts,
        attachmentCount: 0,
        authenticatedReceiptCount: 0,
        tableCounts: const {'money_transactions': 2},
        summary: 'authenticated',
      );

  Future<CompensationTransactionJournal> journal(
    CompensationRecoveryGenerationChoice selected,
  ) async {
    final selectedReport = candidate(
      selected == CompensationRecoveryGenerationChoice.liveGeneration
          ? CompensationGenerationKind.liveGeneration
          : CompensationGenerationKind.preservedCurrentGeneration,
      liveDb.path,
      receiptsLive.path,
    );
    final authorization = FreshRecoveryAuthorization(
      status: FreshRecoveryAuthorizationStatus.authorizedForReviewOnly,
      profileId: profile,
      markerPath: marker.path,
      markerDigest: digest,
      choice: selected,
      selectedGeneration: selectedReport,
      summary: 'test',
    );
    return RestoreCompensationTransactionProtocol().prepare(authorization);
  }

  NativeJournalPreparationReport preparation() =>
      NativeJournalPreparationReport(
        transactionFileName: 'recovery_123.txn.jsonl',
        profileId: profile.value,
        markerPath: marker.path,
        markerDigest: digest,
        snapshotCount: 1,
        durableNativeCapabilities: true,
      );

  test('verifies initial journal and fingerprints both generations read-only',
      () async {
    final preparedJournal = await journal(choice);
    final preflight = RestoreCompensationTransactionPreflight(
      stagingDirectoryResolver: () async => stage.path,
      journalReader: (_) async => [preparedJournal],
    );
    final beforeLive = await liveDb.readAsBytes();
    final beforePreserved = await preservedDb.readAsBytes();

    final report = await preflight.verify(
      preparation: preparation(),
      expectedMarkerDigest: digest,
      explicitChoice: choice,
      candidates: [
        candidate(CompensationGenerationKind.liveGeneration, liveDb.path,
            receiptsLive.path),
        candidate(CompensationGenerationKind.preservedCurrentGeneration,
            preservedDb.path, receiptsPreserved.path),
      ],
    );

    expect(report.verified, isTrue);
    expect(report.journalSnapshotCount, 1);
    expect(report.liveFingerprint.receiptFileCount, 1);
    expect(report.preservedFingerprint.receiptFileCount, 1);
    expect(await liveDb.readAsBytes(), beforeLive);
    expect(await preservedDb.readAsBytes(), beforePreserved);
  });

  test('fingerprintGeneration recomputes one generation without journal access',
      () async {
    var journalReads = 0;
    final preflight = RestoreCompensationTransactionPreflight(
      stagingDirectoryResolver: () async => stage.path,
      journalReader: (_) async {
        journalReads++;
        return const [];
      },
    );

    final fingerprint = await preflight.fingerprintGeneration(
      databasePath: liveDb.path,
      receiptDirectoryPath: receiptsLive.path,
    );

    expect(fingerprint.databaseLength, await liveDb.length());
    expect(fingerprint.receiptFileCount, 1);
    expect(fingerprint.receiptTotalBytes, 3);
    expect(journalReads, 0);
    expect(await liveDb.readAsString(), 'live-db');
  });

  test('blocks when durable journal choice differs from explicit choice',
      () async {
    final preparedJournal = await journal(
      CompensationRecoveryGenerationChoice.preservedCurrentGeneration,
    );
    final preflight = RestoreCompensationTransactionPreflight(
      stagingDirectoryResolver: () async => stage.path,
      journalReader: (_) async => [preparedJournal],
    );
    await expectLater(
      preflight.verify(
        preparation: preparation(),
        expectedMarkerDigest: digest,
        explicitChoice: choice,
        candidates: [
          candidate(CompensationGenerationKind.liveGeneration, liveDb.path,
              receiptsLive.path),
          candidate(CompensationGenerationKind.preservedCurrentGeneration,
              preservedDb.path, receiptsPreserved.path),
        ],
      ),
      throwsStateError,
    );
  });

  test('blocks when either generation is not authenticated', () async {
    final preparedJournal = await journal(choice);
    final preflight = RestoreCompensationTransactionPreflight(
      stagingDirectoryResolver: () async => stage.path,
      journalReader: (_) async => [preparedJournal],
    );
    final invalid = candidate(
      CompensationGenerationKind.preservedCurrentGeneration,
      preservedDb.path,
      receiptsPreserved.path,
    );
    final candidates = [
      candidate(CompensationGenerationKind.liveGeneration, liveDb.path,
          receiptsLive.path),
      CompensationGenerationAuthentication(
        kind: invalid.kind,
        status: CompensationGenerationStatus.authenticationFailed,
        profileId: invalid.profileId,
        markerDigest: invalid.markerDigest,
        databasePath: invalid.databasePath,
        receiptDirectoryPath: invalid.receiptDirectoryPath,
        attachmentCount: 0,
        authenticatedReceiptCount: 0,
        tableCounts: const {},
        summary: 'failed',
      ),
    ];
    await expectLater(
      preflight.verify(
        preparation: preparation(),
        expectedMarkerDigest: digest,
        explicitChoice: choice,
        candidates: candidates,
      ),
      throwsStateError,
    );
  });
}
