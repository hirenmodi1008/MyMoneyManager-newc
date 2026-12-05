import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/backup/restore_compensation_fresh_reauthentication_gate.dart';
import '../../../lib/core/backup/restore_compensation_generation_authenticator.dart';
import '../../../lib/core/backup/restore_compensation_generation_decision_planner.dart';
import '../../../lib/core/backup/restore_compensation_native_journal_preparation.dart';
import '../../../lib/core/profiles/profile_id.dart';

void main() {
  const profile = ProfileId('profile-1');
  const digest =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

  CompensationGenerationAuthentication report(
    CompensationGenerationKind kind, {
    CompensationGenerationStatus status =
        CompensationGenerationStatus.authenticated,
  }) =>
      CompensationGenerationAuthentication(
        kind: kind,
        status: status,
        profileId: profile,
        markerDigest: digest,
        databasePath: '/candidate.db',
        receiptDirectoryPath: '/receipts',
        attachmentCount: 1,
        authenticatedReceiptCount: 1,
        tableCounts: const {'money_transactions': 1},
        summary: 'authenticated test candidate',
      );

  RestoreCompensationGenerationComparison reviewed() =>
      RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: profile,
        markerPath: '/staging/restore_compensation_profile-1_1.json',
        candidates: [
          report(CompensationGenerationKind.liveGeneration),
          report(CompensationGenerationKind.preservedCurrentGeneration),
        ],
      );

  test('changed marker blocks before native journal preparation', () async {
    var authenticationCalls = 0;
    final coordinator = FreshAuthorizedNativeJournalPreparationCoordinator(
      readCurrentMarkerDigest: (_) async => 'b' * 64,
      authenticateCandidates: () async {
        authenticationCalls++;
        return [
          report(CompensationGenerationKind.liveGeneration),
          report(CompensationGenerationKind.preservedCurrentGeneration),
        ];
      },
    );

    await expectLater(
      coordinator.authorizeAndPrepare(
        reviewedComparison: reviewed(),
        explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
        transactionFileName: 'test.txn.jsonl',
      ),
      throwsStateError,
    );
    expect(authenticationCalls, 0);
  });

  test(
      'unreviewed choice is rejected before marker read or candidate authentication',
      () async {
    var markerReads = 0;
    var authenticationCalls = 0;
    final comparison = RestoreCompensationGenerationDecisionPlanner().compare(
      expectedProfileId: profile,
      markerPath: '/staging/restore_compensation_profile-1_1.json',
      candidates: [
        report(
          CompensationGenerationKind.liveGeneration,
          status: CompensationGenerationStatus.authenticationFailed,
        ),
        report(CompensationGenerationKind.preservedCurrentGeneration),
      ],
    );
    final coordinator = FreshAuthorizedNativeJournalPreparationCoordinator(
      readCurrentMarkerDigest: (_) async {
        markerReads++;
        return digest;
      },
      authenticateCandidates: () async {
        authenticationCalls++;
        return [
          report(CompensationGenerationKind.liveGeneration),
          report(CompensationGenerationKind.preservedCurrentGeneration),
        ];
      },
    );

    await expectLater(
      coordinator.authorizeAndPrepare(
        reviewedComparison: comparison,
        explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
        transactionFileName: 'test.txn.jsonl',
      ),
      throwsStateError,
    );
    expect(markerReads, 0);
    expect(authenticationCalls, 0);
  });

  test('freshly unauthenticated selected candidate blocks journal preparation',
      () async {
    var authenticationCalls = 0;
    final coordinator = FreshAuthorizedNativeJournalPreparationCoordinator(
      readCurrentMarkerDigest: (_) async => digest,
      authenticateCandidates: () async {
        authenticationCalls++;
        return [
          report(
            CompensationGenerationKind.liveGeneration,
            status: CompensationGenerationStatus.authenticationFailed,
          ),
          report(CompensationGenerationKind.preservedCurrentGeneration),
        ];
      },
    );

    await expectLater(
      coordinator.authorizeAndPrepare(
        reviewedComparison: reviewed(),
        explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
        transactionFileName: 'test.txn.jsonl',
      ),
      throwsStateError,
    );
    expect(authenticationCalls, 1);
  });

  test(
      'fresh selected candidate is not substituted with another valid candidate',
      () async {
    final coordinator = FreshAuthorizedNativeJournalPreparationCoordinator(
      readCurrentMarkerDigest: (_) async => digest,
      authenticateCandidates: () async => [
        report(
          CompensationGenerationKind.liveGeneration,
          status: CompensationGenerationStatus.authenticationFailed,
        ),
        report(CompensationGenerationKind.preservedCurrentGeneration),
      ],
    );

    await expectLater(
      coordinator.authorizeAndPrepare(
        reviewedComparison: reviewed(),
        explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
        transactionFileName: 'test.txn.jsonl',
      ),
      throwsStateError,
    );
  });

  test('marker read failure aborts before candidate authentication', () async {
    var markerReads = 0;
    var authenticationCalls = 0;
    final coordinator = FreshAuthorizedNativeJournalPreparationCoordinator(
      readCurrentMarkerDigest: (_) async {
        markerReads++;
        throw StateError('marker read failed');
      },
      authenticateCandidates: () async {
        authenticationCalls++;
        return [
          report(CompensationGenerationKind.liveGeneration),
          report(CompensationGenerationKind.preservedCurrentGeneration),
        ];
      },
    );

    await expectLater(
      coordinator.authorizeAndPrepare(
        reviewedComparison: reviewed(),
        explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
        transactionFileName: 'test.txn.jsonl',
      ),
      throwsStateError,
    );
    expect(markerReads, 1);
    expect(authenticationCalls, 0);
  });

  test('candidate authentication exception aborts journal preparation',
      () async {
    var authenticationCalls = 0;
    final coordinator = FreshAuthorizedNativeJournalPreparationCoordinator(
      readCurrentMarkerDigest: (_) async => digest,
      authenticateCandidates: () async {
        authenticationCalls++;
        throw StateError('candidate authentication failed');
      },
    );

    await expectLater(
      coordinator.authorizeAndPrepare(
        reviewedComparison: reviewed(),
        explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
        transactionFileName: 'test.txn.jsonl',
      ),
      throwsStateError,
    );
    expect(authenticationCalls, 1);
  });

  test('choice absent from reviewed comparison is rejected before callbacks',
      () async {
    var markerReads = 0;
    var authenticationCalls = 0;
    final comparison = RestoreCompensationGenerationDecisionPlanner().compare(
      expectedProfileId: profile,
      markerPath: '/staging/restore_compensation_profile-1_1.json',
      candidates: [
        report(
          CompensationGenerationKind.liveGeneration,
          status: CompensationGenerationStatus.authenticationFailed,
        ),
        report(
          CompensationGenerationKind.preservedCurrentGeneration,
          status: CompensationGenerationStatus.authenticationFailed,
        ),
      ],
    );
    final coordinator = FreshAuthorizedNativeJournalPreparationCoordinator(
      readCurrentMarkerDigest: (_) async {
        markerReads++;
        return digest;
      },
      authenticateCandidates: () async {
        authenticationCalls++;
        return [
          report(CompensationGenerationKind.liveGeneration),
          report(CompensationGenerationKind.preservedCurrentGeneration),
        ];
      },
    );

    await expectLater(
      coordinator.authorizeAndPrepare(
        reviewedComparison: comparison,
        explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
        transactionFileName: 'test.txn.jsonl',
      ),
      throwsStateError,
    );
    expect(markerReads, 0);
    expect(authenticationCalls, 0);
  });
}
