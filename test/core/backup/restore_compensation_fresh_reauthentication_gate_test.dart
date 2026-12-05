import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_fresh_reauthentication_gate.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_authenticator.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_decision_planner.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  const profile = ProfileId('profile-1');
  const digest =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

  CompensationGenerationAuthentication report(
    CompensationGenerationKind kind,
    CompensationGenerationStatus status,
  ) =>
      CompensationGenerationAuthentication(
        kind: kind,
        status: status,
        profileId: profile,
        markerDigest: digest,
        databasePath: '/candidate.db',
        receiptDirectoryPath: '/receipts',
        attachmentCount:
            status == CompensationGenerationStatus.authenticated ? 1 : null,
        authenticatedReceiptCount:
            status == CompensationGenerationStatus.authenticated ? 1 : null,
        tableCounts: const {'money_transactions': 4},
        summary: 'test',
      );

  RestoreCompensationGenerationComparison reviewed() =>
      RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: profile,
        markerPath: '/staging/restore_compensation_profile-1_1.json',
        candidates: [
          report(CompensationGenerationKind.liveGeneration,
              CompensationGenerationStatus.authenticated),
          report(CompensationGenerationKind.preservedCurrentGeneration,
              CompensationGenerationStatus.authenticated),
        ],
      );

  test('fresh unchanged journal and authenticated selection pass review gate',
      () async {
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async => digest,
      authenticateCandidates: () async => [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated),
        report(CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated),
      ],
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status,
        FreshRecoveryAuthorizationStatus.authorizedForReviewOnly);
    expect(result.selectedGeneration!.fullyAuthenticated, isTrue);
    expect(result.canMutate, isFalse);
    expect(result.canUnlockProfile, isFalse);
  });

  test('changed journal invalidates prior review before reauthentication',
      () async {
    var authenticationCalls = 0;
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async => 'b' * 64,
      authenticateCandidates: () async {
        authenticationCalls++;
        return [
          report(CompensationGenerationKind.liveGeneration,
              CompensationGenerationStatus.authenticated),
          report(CompensationGenerationKind.preservedCurrentGeneration,
              CompensationGenerationStatus.authenticated),
        ];
      },
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(authenticationCalls, 0);
  });

  test('selected generation failing fresh authentication blocks', () async {
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async => digest,
      authenticateCandidates: () async => [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticationFailed),
        report(CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated),
      ],
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(result.choice, isNull);
  });

  test('fresh reports bound to another profile are rejected', () async {
    final wrongProfile = CompensationGenerationAuthentication(
      kind: CompensationGenerationKind.liveGeneration,
      status: CompensationGenerationStatus.authenticated,
      profileId: const ProfileId('other-profile'),
      markerDigest: digest,
      databasePath: '/other.db',
      receiptDirectoryPath: '/other-receipts',
      attachmentCount: 0,
      authenticatedReceiptCount: 0,
      tableCounts: const {},
      summary: 'wrong profile',
    );
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async => digest,
      authenticateCandidates: () async => [
        wrongProfile,
        report(CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated),
      ],
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
  });

  test('duplicate fresh generation reports block authorization', () async {
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async => digest,
      authenticateCandidates: () async => [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated),
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated),
      ],
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(result.choice, isNull);
    expect(result.selectedGeneration, isNull);
  });

  test('incomplete fresh generation pair blocks authorization', () async {
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async => digest,
      authenticateCandidates: () async => [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated),
      ],
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(result.choice, isNull);
  });

  test('fresh generation reports with different journal digests are rejected',
      () async {
    final inconsistent = CompensationGenerationAuthentication(
      kind: CompensationGenerationKind.preservedCurrentGeneration,
      status: CompensationGenerationStatus.authenticated,
      profileId: profile,
      markerDigest: 'b' * 64,
      databasePath: '/candidate.db',
      receiptDirectoryPath: '/receipts',
      attachmentCount: 1,
      authenticatedReceiptCount: 1,
      tableCounts: const {'money_transactions': 4},
      summary: 'inconsistent journal digest',
    );
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async => digest,
      authenticateCandidates: () async => [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated),
        inconsistent,
      ],
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(result.choice, isNull);
  });

  test('malformed current journal digest blocks before authentication',
      () async {
    var authenticationCalls = 0;
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async => 'g' * 64,
      authenticateCandidates: () async {
        authenticationCalls++;
        return [
          report(CompensationGenerationKind.liveGeneration,
              CompensationGenerationStatus.authenticated),
          report(CompensationGenerationKind.preservedCurrentGeneration,
              CompensationGenerationStatus.authenticated),
        ];
      },
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(authenticationCalls, 0);
  });

  test('journal read exception fails closed before authentication', () async {
    var authenticationCalls = 0;
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async => throw StateError('read failed'),
      authenticateCandidates: () async {
        authenticationCalls++;
        return <CompensationGenerationAuthentication>[];
      },
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(authenticationCalls, 0);
  });

  test('fresh authentication exception fails closed', () async {
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async => digest,
      authenticateCandidates: () async =>
          throw StateError('authentication failed'),
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(result.choice, isNull);
    expect(result.selectedGeneration, isNull);
  });

  test('choice absent from reviewed comparison blocks before journal read',
      () async {
    var journalReadCalls = 0;
    var authenticationCalls = 0;
    final onlyLiveAvailable =
        RestoreCompensationGenerationDecisionPlanner().compare(
      expectedProfileId: profile,
      markerPath: '/staging/restore_compensation_profile-1_1.json',
      candidates: [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated),
        report(CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.unavailable),
      ],
    );

    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async {
        journalReadCalls++;
        return digest;
      },
      authenticateCandidates: () async {
        authenticationCalls++;
        return [
          report(CompensationGenerationKind.liveGeneration,
              CompensationGenerationStatus.authenticated),
          report(CompensationGenerationKind.preservedCurrentGeneration,
              CompensationGenerationStatus.authenticated),
        ];
      },
    ).authorize(
      reviewedComparison: onlyLiveAvailable,
      explicitChoice:
          CompensationRecoveryGenerationChoice.preservedCurrentGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(result.choice, isNull);
    expect(journalReadCalls, 0);
    expect(authenticationCalls, 0);
  });

  test('journal change during fresh authentication blocks authorization',
      () async {
    var journalReadCalls = 0;
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async {
        journalReadCalls++;
        return journalReadCalls == 1 ? digest : 'b' * 64;
      },
      authenticateCandidates: () async => [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated),
        report(CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated),
      ],
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(result.choice, isNull);
    expect(result.selectedGeneration, isNull);
    expect(journalReadCalls, 2);
  });

  test('post-authentication journal read exception fails closed', () async {
    var journalReadCalls = 0;
    final result = await RestoreCompensationFreshReauthenticationGate(
      readCurrentMarkerDigest: (_) async {
        journalReadCalls++;
        if (journalReadCalls == 2) {
          throw StateError('second read failed');
        }
        return digest;
      },
      authenticateCandidates: () async => [
        report(CompensationGenerationKind.liveGeneration,
            CompensationGenerationStatus.authenticated),
        report(CompensationGenerationKind.preservedCurrentGeneration,
            CompensationGenerationStatus.authenticated),
      ],
    ).authorize(
      reviewedComparison: reviewed(),
      explicitChoice: CompensationRecoveryGenerationChoice.liveGeneration,
    );

    expect(result.status, FreshRecoveryAuthorizationStatus.blocked);
    expect(result.choice, isNull);
    expect(journalReadCalls, 2);
  });
}
