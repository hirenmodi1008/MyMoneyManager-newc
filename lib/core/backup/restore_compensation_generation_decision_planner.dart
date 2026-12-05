import '../profiles/profile_id.dart';
import 'restore_compensation_generation_authenticator.dart';

enum CompensationRecoveryDecisionStatus {
  blocked,
  explicitChoiceRequired,
}

enum CompensationRecoveryGenerationChoice {
  liveGeneration,
  preservedCurrentGeneration,
}

class CompensationGenerationCountDifference {
  const CompensationGenerationCountDifference({
    required this.liveCount,
    required this.preservedCurrentCount,
  });

  final int? liveCount;
  final int? preservedCurrentCount;

  int? get difference => liveCount == null || preservedCurrentCount == null
      ? null
      : liveCount! - preservedCurrentCount!;
}

/// A read-only comparison. Count differences are evidence for review, not
/// proof of corruption or a reason to prefer either generation.
class RestoreCompensationGenerationComparison {
  const RestoreCompensationGenerationComparison({
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.status,
    required this.authenticatedChoices,
    required this.countDifferences,
    required this.summary,
  });

  final ProfileId profileId;
  final String markerPath;
  final String markerDigest;
  final CompensationRecoveryDecisionStatus status;
  final List<CompensationRecoveryGenerationChoice> authenticatedChoices;
  final Map<String, CompensationGenerationCountDifference> countDifferences;
  final String summary;

  bool get requiresExplicitUserChoice =>
      status == CompensationRecoveryDecisionStatus.explicitChoiceRequired;
  bool get canExecuteRecovery => false;
  bool get canUnlockProfile => false;
  bool get preservesAllArtifacts => true;

  /// Validates a user's selection against this comparison only. This is not
  /// an execution authorization: the caller must rescan and reauthenticate
  /// both candidates immediately before any future recovery operation.
  CompensationRecoveryGenerationChoice validateExplicitChoice(
    CompensationRecoveryGenerationChoice choice,
  ) {
    if (!requiresExplicitUserChoice || !authenticatedChoices.contains(choice)) {
      throw StateError(
          'The selected generation is not an authenticated recovery option.');
    }
    return choice;
  }
}

/// Compares only cryptographically authenticated reports. It never infers
/// validity from file existence or row counts and never mutates recovery data.
class RestoreCompensationGenerationDecisionPlanner {
  RestoreCompensationGenerationComparison compare({
    required ProfileId expectedProfileId,
    required String markerPath,
    required List<CompensationGenerationAuthentication> candidates,
  }) {
    if (markerPath.trim().isEmpty || candidates.length != 2) {
      throw ArgumentError(
          'A marker path and exactly two generation reports are required.');
    }
    final byKind =
        <CompensationGenerationKind, CompensationGenerationAuthentication>{};
    for (final candidate in candidates) {
      final authenticatedCountsAreValid = !candidate.fullyAuthenticated ||
          (candidate.attachmentCount != null &&
              candidate.authenticatedReceiptCount != null &&
              candidate.attachmentCount! >= 0 &&
              candidate.authenticatedReceiptCount! >= 0 &&
              candidate.authenticatedReceiptCount == candidate.attachmentCount);
      if (candidate.profileId != expectedProfileId ||
          candidate.tableCounts.values.any((count) => count < 0) ||
          !authenticatedCountsAreValid) {
        throw ArgumentError(
          'Generation report has a profile mismatch or invalid authenticated comparison data.',
        );
      }
      if (byKind.containsKey(candidate.kind)) {
        throw ArgumentError('Duplicate generation report.');
      }
      byKind[candidate.kind] = candidate;
    }
    final live = byKind[CompensationGenerationKind.liveGeneration];
    final preserved =
        byKind[CompensationGenerationKind.preservedCurrentGeneration];
    if (live == null || preserved == null) {
      throw ArgumentError('Both named generation reports are required.');
    }

    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(live.markerDigest) ||
        live.markerDigest != preserved.markerDigest) {
      throw ArgumentError(
        'Generation reports must share one canonical SHA-256 compensation journal fingerprint.',
      );
    }

    final choices = <CompensationRecoveryGenerationChoice>[];
    if (live.fullyAuthenticated) {
      choices.add(CompensationRecoveryGenerationChoice.liveGeneration);
    }
    if (preserved.fullyAuthenticated) {
      choices
          .add(CompensationRecoveryGenerationChoice.preservedCurrentGeneration);
    }

    final keys = <String>{
      ...live.tableCounts.keys,
      ...preserved.tableCounts.keys
    };
    final differences = <String, CompensationGenerationCountDifference>{};
    for (final key in keys) {
      differences[key] = CompensationGenerationCountDifference(
        liveCount: live.tableCounts[key],
        preservedCurrentCount: preserved.tableCounts[key],
      );
    }

    final status = choices.isEmpty
        ? CompensationRecoveryDecisionStatus.blocked
        : CompensationRecoveryDecisionStatus.explicitChoiceRequired;
    final summary = choices.isEmpty
        ? 'No complete generation passed cryptographic authentication. Recovery is blocked. Preserve all artifacts, keep the profile locked, and require specialist review.'
        : choices.length == 2
            ? 'Both generations authenticated. Differences in table or attachment counts are informational only. No generation is preferred; require the user to choose explicitly after reviewing the comparison.'
            : 'Only one generation authenticated. It is the sole eligible candidate, but it is not automatically selected or restored. Require explicit user confirmation and a fresh authentication before execution.';
    return RestoreCompensationGenerationComparison(
      profileId: expectedProfileId,
      markerPath: markerPath,
      markerDigest: live.markerDigest,
      status: status,
      authenticatedChoices: List.unmodifiable(choices),
      countDifferences: Map.unmodifiable(differences),
      summary: summary,
    );
  }
}
