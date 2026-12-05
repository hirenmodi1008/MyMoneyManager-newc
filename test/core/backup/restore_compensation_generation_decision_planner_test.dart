import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_authenticator.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_decision_planner.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  const profile = ProfileId('profile-1');

  CompensationGenerationAuthentication report(
    CompensationGenerationKind kind,
    CompensationGenerationStatus status, {
    Map<String, int> counts = const {'money_transactions': 4},
    String markerDigest =
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  }) =>
      CompensationGenerationAuthentication(
        kind: kind,
        status: status,
        profileId: profile,
        markerDigest: markerDigest,
        databasePath: '/candidate.db',
        receiptDirectoryPath: '/receipts',
        attachmentCount:
            status == CompensationGenerationStatus.authenticated ? 1 : null,
        authenticatedReceiptCount:
            status == CompensationGenerationStatus.authenticated ? 1 : null,
        tableCounts: counts,
        summary: 'test',
      );

  test('both authenticated candidates require an explicit choice', () {
    final result = RestoreCompensationGenerationDecisionPlanner().compare(
      expectedProfileId: profile,
      markerPath: '/staging/restore_compensation_profile-1_1.json',
      candidates: [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated),
        report(CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated,
            counts: const {'money_transactions': 5}),
      ],
    );
    expect(result.requiresExplicitUserChoice, isTrue);
    expect(result.authenticatedChoices, hasLength(2));
    expect(result.countDifferences['money_transactions']!.difference, -1);
    expect(result.canExecuteRecovery, isFalse);
    expect(result.canUnlockProfile, isFalse);
    expect(result.preservesAllArtifacts, isTrue);
    expect(
      result.validateExplicitChoice(
          CompensationRecoveryGenerationChoice.liveGeneration),
      CompensationRecoveryGenerationChoice.liveGeneration,
    );
  });

  test('one authenticated candidate is eligible but never auto-selected', () {
    final result = RestoreCompensationGenerationDecisionPlanner().compare(
      expectedProfileId: profile,
      markerPath: '/staging/marker.json',
      candidates: [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticationFailed),
        report(CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated),
      ],
    );
    expect(result.authenticatedChoices,
        [CompensationRecoveryGenerationChoice.preservedCurrentGeneration]);
    expect(result.requiresExplicitUserChoice, isTrue);
    expect(
      () => result.validateExplicitChoice(
          CompensationRecoveryGenerationChoice.liveGeneration),
      throwsStateError,
    );
  });

  test('no authenticated candidates blocks recovery', () {
    final result = RestoreCompensationGenerationDecisionPlanner().compare(
      expectedProfileId: profile,
      markerPath: '/staging/marker.json',
      candidates: [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.unavailable),
        report(CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticationFailed),
      ],
    );
    expect(result.status, CompensationRecoveryDecisionStatus.blocked);
    expect(result.authenticatedChoices, isEmpty);
    expect(
      () => result.validateExplicitChoice(
          CompensationRecoveryGenerationChoice.liveGeneration),
      throwsStateError,
    );
  });

  test('duplicate generation reports are rejected', () {
    expect(
      () => RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: profile,
        markerPath: '/staging/marker.json',
        candidates: [
          report(CompensationGenerationKind.liveGeneration,
              CompensationGenerationStatus.authenticated),
          report(CompensationGenerationKind.liveGeneration,
              CompensationGenerationStatus.authenticated),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('negative table counts are rejected as invalid comparison data', () {
    expect(
      () => RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: profile,
        markerPath: '/staging/marker.json',
        candidates: [
          report(
            CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated,
            counts: const {'money_transactions': -1},
          ),
          report(
            CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated,
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('empty journal digest is rejected', () {
    expect(
      () => RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: profile,
        markerPath: '/staging/marker.json',
        candidates: [
          report(
            CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated,
            markerDigest: '',
          ),
          report(
            CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated,
            markerDigest: '',
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('short journal digest is rejected', () {
    expect(
      () => RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: profile,
        markerPath: '/staging/marker.json',
        candidates: [
          report(
            CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated,
            markerDigest: 'a' * 63,
          ),
          report(
            CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated,
            markerDigest: 'a' * 63,
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('non-hexadecimal journal digest is rejected', () {
    expect(
      () => RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: profile,
        markerPath: '/staging/marker.json',
        candidates: [
          report(
            CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated,
            markerDigest: '${'a' * 63}g',
          ),
          report(
            CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated,
            markerDigest: '${'a' * 63}g',
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('authenticated report with missing attachment counts is rejected', () {
    final incomplete = CompensationGenerationAuthentication(
      kind: CompensationGenerationKind.liveGeneration,
      status: CompensationGenerationStatus.authenticated,
      profileId: profile,
      markerDigest: 'a' * 64,
      databasePath: '/candidate.db',
      receiptDirectoryPath: '/receipts',
      attachmentCount: null,
      authenticatedReceiptCount: null,
      tableCounts: const {'money_transactions': 4},
      summary: 'incomplete authenticated counts',
    );

    expect(
      () => RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: profile,
        markerPath: '/staging/marker.json',
        candidates: [
          incomplete,
          report(
            CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated,
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('authenticated report with negative attachment count is rejected', () {
    final invalid = CompensationGenerationAuthentication(
      kind: CompensationGenerationKind.liveGeneration,
      status: CompensationGenerationStatus.authenticated,
      profileId: profile,
      markerDigest: 'a' * 64,
      databasePath: '/candidate.db',
      receiptDirectoryPath: '/receipts',
      attachmentCount: -1,
      authenticatedReceiptCount: -1,
      tableCounts: const {'money_transactions': 4},
      summary: 'negative authenticated counts',
    );

    expect(
      () => RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: profile,
        markerPath: '/staging/marker.json',
        candidates: [
          invalid,
          report(
            CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated,
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('authenticated receipt count must match attachment count', () {
    final mismatched = CompensationGenerationAuthentication(
      kind: CompensationGenerationKind.liveGeneration,
      status: CompensationGenerationStatus.authenticated,
      profileId: profile,
      markerDigest: 'a' * 64,
      databasePath: '/candidate.db',
      receiptDirectoryPath: '/receipts',
      attachmentCount: 3,
      authenticatedReceiptCount: 2,
      tableCounts: const {'money_transactions': 4},
      summary: 'mismatched receipt counts',
    );

    expect(
      () => RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: profile,
        markerPath: '/staging/marker.json',
        candidates: [
          mismatched,
          report(
            CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated,
          ),
        ],
      ),
      throwsArgumentError,
    );
  });
}
