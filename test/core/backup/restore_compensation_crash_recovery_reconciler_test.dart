import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_crash_recovery_reconciler.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_authenticator.dart';
import 'package:my_money_manager/core/backup/restore_compensation_native_capabilities.dart';
import 'package:my_money_manager/core/backup/restore_compensation_transaction_protocol.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  const profile = ProfileId('profile-1');
  const marker = '/private/staging/restore_compensation_profile-1_123.json';
  const digest =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

  CompensationTransactionJournal snapshot({
    String phase = 'prepared',
    List<String> completed = const [],
    String? inFlight,
  }) {
    return CompensationTransactionJournal.decode('''
      {
        "v": 1,
        "profile_id": "profile-1",
        "marker_path": "$marker",
        "marker_sha256": "$digest",
        "choice": "liveGeneration",
        "phase": "$phase",
        "completed_operations": ${_jsonList(completed)},
        "in_flight_operation": ${inFlight == null ? 'null' : '"$inFlight"'},
        "last_error_code": null
      }
    ''');
  }

  CompensationGenerationAuthentication candidate(
    CompensationGenerationKind kind, {
    CompensationGenerationStatus status =
        CompensationGenerationStatus.authenticated,
    String markerDigest = digest,
  }) =>
      CompensationGenerationAuthentication(
        kind: kind,
        status: status,
        profileId: profile,
        markerDigest: markerDigest,
        databasePath: '/private/${kind.name}.db',
        receiptDirectoryPath: '/private/${kind.name}_receipts',
        attachmentCount: 1,
        authenticatedReceiptCount: 1,
        tableCounts: const {'transactions': 2},
        summary: 'test report',
      );

  final reconciler = RestoreCompensationCrashRecoveryReconciler();
  const sourceOnly = StagedPromotionRecoveryReport(
    StagedPromotionRecoveryState.sourceOnly,
  );

  test('matching journal and authenticated candidates remain review-only', () {
    final report = reconciler.reconcile(
      expectedProfileId: profile,
      expectedMarkerPath: marker,
      expectedMarkerDigest: digest,
      journalSnapshots: [snapshot()],
      candidates: [
        candidate(CompensationGenerationKind.liveGeneration),
        candidate(CompensationGenerationKind.preservedCurrentGeneration),
      ],
      stagingReport: sourceOnly,
    );
    expect(report.status,
        CrashRecoveryReconciliationStatus.authenticatedCandidatesAvailable);
    expect(report.authenticatedChoices, hasLength(2));
    expect(report.canExecuteRecovery, isFalse);
    expect(report.canUnlockProfile, isFalse);
    expect(report.canDeleteArtifacts, isFalse);
    expect(report.requiresManualReview, isTrue);
  });

  test('truncated journal prefix forces manual review', () {
    final prepared = snapshot();
    final intent = prepared.begin(
      CompensationTransactionOperation.preserveLiveDatabase,
    );
    final completed = intent.completeInFlight();
    final report = reconciler.reconcile(
      expectedProfileId: profile,
      expectedMarkerPath: marker,
      expectedMarkerDigest: digest,
      journalSnapshots: [completed],
      candidates: [
        candidate(CompensationGenerationKind.liveGeneration),
        candidate(CompensationGenerationKind.preservedCurrentGeneration),
      ],
      stagingReport: sourceOnly,
    );
    expect(report.status,
        CrashRecoveryReconciliationStatus.manualReviewRequired);
    expect(
      report.reasons.any((reason) => reason.contains('initial prepared')),
      isTrue,
    );
    expect(report.canExecuteRecovery, isFalse);
  });

  test('skipped journal transition forces manual review', () {
    final prepared = snapshot();
    final completed = prepared
        .begin(CompensationTransactionOperation.preserveLiveDatabase)
        .completeInFlight();
    final report = reconciler.reconcile(
      expectedProfileId: profile,
      expectedMarkerPath: marker,
      expectedMarkerDigest: digest,
      journalSnapshots: [prepared, completed],
      candidates: [
        candidate(CompensationGenerationKind.liveGeneration),
        candidate(CompensationGenerationKind.preservedCurrentGeneration),
      ],
      stagingReport: sourceOnly,
    );
    expect(report.status,
        CrashRecoveryReconciliationStatus.manualReviewRequired);
  });

  test(
      'in-flight operation forces manual review even when candidates authenticate',
      () {
    final report = reconciler.reconcile(
      expectedProfileId: profile,
      expectedMarkerPath: marker,
      expectedMarkerDigest: digest,
      journalSnapshots: [
        snapshot(
          inFlight: CompensationTransactionOperation.preserveLiveDatabase.name,
        ),
      ],
      candidates: [
        candidate(CompensationGenerationKind.liveGeneration),
        candidate(CompensationGenerationKind.preservedCurrentGeneration),
      ],
      stagingReport: sourceOnly,
    );
    expect(
        report.status, CrashRecoveryReconciliationStatus.manualReviewRequired);
    expect(report.inFlightOperation,
        CompensationTransactionOperation.preserveLiveDatabase);
  });

  test('journal identity mismatch blocks reconciliation', () {
    final report = reconciler.reconcile(
      expectedProfileId: profile,
      expectedMarkerPath: marker,
      expectedMarkerDigest: digest,
      journalSnapshots: [
        snapshot().toJson().letDecodeWithDigest(
            'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'),
      ],
      candidates: [
        candidate(CompensationGenerationKind.liveGeneration),
        candidate(CompensationGenerationKind.preservedCurrentGeneration),
      ],
      stagingReport: sourceOnly,
    );
    expect(
        report.status, CrashRecoveryReconciliationStatus.manualReviewRequired);
  });

  test('ambiguous native staging state forces manual review', () {
    final report = reconciler.reconcile(
      expectedProfileId: profile,
      expectedMarkerPath: marker,
      expectedMarkerDigest: digest,
      journalSnapshots: [snapshot()],
      candidates: [
        candidate(CompensationGenerationKind.liveGeneration),
        candidate(CompensationGenerationKind.preservedCurrentGeneration),
      ],
      stagingReport: const StagedPromotionRecoveryReport(
        StagedPromotionRecoveryState.sourceAndDestination,
      ),
    );
    expect(
        report.status, CrashRecoveryReconciliationStatus.manualReviewRequired);
  });

  test('authentication reports from a different marker cannot qualify', () {
    final report = reconciler.reconcile(
      expectedProfileId: profile,
      expectedMarkerPath: marker,
      expectedMarkerDigest: digest,
      journalSnapshots: [snapshot()],
      candidates: [
        candidate(CompensationGenerationKind.liveGeneration,
            markerDigest:
                'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'),
        candidate(CompensationGenerationKind.preservedCurrentGeneration),
      ],
      stagingReport: sourceOnly,
    );
    expect(
        report.status, CrashRecoveryReconciliationStatus.manualReviewRequired);
    expect(report.authenticatedChoices, hasLength(1));
  });
}

String _jsonList(List<String> values) =>
    '[${values.map((value) => '"$value"').join(',')}]';

extension _DecodeWithDigest on Map<String, Object?> {
  CompensationTransactionJournal letDecodeWithDigest(String digest) {
    final updated = Map<String, Object?>.from(this)..['marker_sha256'] = digest;
    final encoded = updated.entries
        .map((entry) => '"${entry.key}":${_jsonValue(entry.value)}')
        .join(',');
    return CompensationTransactionJournal.decode('{$encoded}');
  }
}

String _jsonValue(Object? value) {
  if (value == null) return 'null';
  if (value is String) return '"$value"';
  if (value is List) return '[${value.map(_jsonValue).join(',')}]';
  return value.toString();
}
