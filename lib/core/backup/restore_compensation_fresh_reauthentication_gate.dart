import '../profiles/profile_id.dart';
import 'restore_compensation_generation_authenticator.dart';
import 'restore_compensation_generation_decision_planner.dart';

enum FreshRecoveryAuthorizationStatus {
  authorizedForReviewOnly,
  blocked,
}

/// A fresh, profile-bound authentication snapshot. This is deliberately not a
/// filesystem mutation permit and cannot unlock a profile.
class FreshRecoveryAuthorization {
  const FreshRecoveryAuthorization({
    required this.status,
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.choice,
    required this.selectedGeneration,
    required this.summary,
  });

  final FreshRecoveryAuthorizationStatus status;
  final ProfileId profileId;
  final String markerPath;
  final String markerDigest;
  final CompensationRecoveryGenerationChoice? choice;
  final CompensationGenerationAuthentication? selectedGeneration;
  final String summary;

  bool get canMutate => false;
  bool get canUnlockProfile => false;
  bool get requiresExecutionStage => true;
}

/// Re-authenticates after the user has explicitly selected a candidate.
/// A changed compensation journal or changed authentication result invalidates
/// the old review. No file is moved, replaced, or deleted here.
class RestoreCompensationFreshReauthenticationGate {
  RestoreCompensationFreshReauthenticationGate({
    required Future<String> Function(String markerPath) readCurrentMarkerDigest,
    required Future<List<CompensationGenerationAuthentication>> Function()
        authenticateCandidates,
    RestoreCompensationGenerationDecisionPlanner? planner,
  })  : _readCurrentMarkerDigest = readCurrentMarkerDigest,
        _authenticateCandidates = authenticateCandidates,
        _planner = planner ?? RestoreCompensationGenerationDecisionPlanner();

  final Future<String> Function(String markerPath) _readCurrentMarkerDigest;
  final Future<List<CompensationGenerationAuthentication>> Function()
      _authenticateCandidates;
  final RestoreCompensationGenerationDecisionPlanner _planner;

  Future<FreshRecoveryAuthorization> authorize({
    required RestoreCompensationGenerationComparison reviewedComparison,
    required CompensationRecoveryGenerationChoice explicitChoice,
  }) async {
    try {
      reviewedComparison.validateExplicitChoice(explicitChoice);
    } on StateError {
      return _blocked(
        reviewedComparison,
        'The explicit generation choice is not available in the reviewed comparison. Start a new review before continuing.',
      );
    }

    late final String currentDigest;
    try {
      currentDigest = await _readCurrentMarkerDigest(
        reviewedComparison.markerPath,
      );
    } on Object {
      return _blocked(
        reviewedComparison,
        'The compensation journal could not be re-read safely. Start a new review after resolving the read error.',
      );
    }
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(currentDigest) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(reviewedComparison.markerDigest) ||
        currentDigest != reviewedComparison.markerDigest) {
      return _blocked(
        reviewedComparison,
        'The compensation journal changed after review. Start a new review and authentication.',
      );
    }

    late final List<CompensationGenerationAuthentication> freshCandidates;
    try {
      freshCandidates = await _authenticateCandidates();
    } on Object {
      return _blocked(
        reviewedComparison,
        'Fresh generation authentication could not be completed safely. Recovery remains blocked.',
      );
    }
    late final RestoreCompensationGenerationComparison freshComparison;
    try {
      freshComparison = _planner.compare(
        expectedProfileId: reviewedComparison.profileId,
        markerPath: reviewedComparison.markerPath,
        candidates: freshCandidates,
      );
    } on Object {
      return _blocked(
        reviewedComparison,
        'Fresh authentication reports could not be validated safely. Recovery remains blocked.',
      );
    }
    if (freshComparison.markerDigest != reviewedComparison.markerDigest ||
        freshComparison.markerPath != reviewedComparison.markerPath ||
        freshComparison.profileId != reviewedComparison.profileId) {
      return _blocked(
        reviewedComparison,
        'Fresh authentication is not bound to the reviewed profile and journal. Recovery remains blocked.',
      );
    }

    // Recheck after authentication too. The journal may change while the
    // candidate database and receipt generations are being inspected.
    late final String postAuthenticationDigest;
    try {
      postAuthenticationDigest = await _readCurrentMarkerDigest(
        reviewedComparison.markerPath,
      );
    } on Object {
      return _blocked(
        reviewedComparison,
        'The compensation journal could not be re-read after fresh authentication. Recovery remains blocked.',
      );
    }
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(postAuthenticationDigest) ||
        postAuthenticationDigest != reviewedComparison.markerDigest) {
      return _blocked(
        reviewedComparison,
        'The compensation journal changed during fresh authentication. Start a new review and authentication.',
      );
    }

    if (!freshComparison.authenticatedChoices.contains(explicitChoice)) {
      return _blocked(
        reviewedComparison,
        'The selected generation did not pass fresh authentication. Recovery remains blocked.',
      );
    }

    final selectedKind =
        explicitChoice == CompensationRecoveryGenerationChoice.liveGeneration
            ? CompensationGenerationKind.liveGeneration
            : CompensationGenerationKind.preservedCurrentGeneration;
    final selected = freshCandidates.singleWhere(
      (candidate) => candidate.kind == selectedKind,
    );
    return FreshRecoveryAuthorization(
      status: FreshRecoveryAuthorizationStatus.authorizedForReviewOnly,
      profileId: reviewedComparison.profileId,
      markerPath: reviewedComparison.markerPath,
      markerDigest: reviewedComparison.markerDigest,
      choice: explicitChoice,
      selectedGeneration: selected,
      summary:
          'The explicit choice passed fresh authentication against the unchanged compensation journal. This result is review-only. A separate transactional execution stage must recheck paths and preserve rollback data before making any changes.',
    );
  }

  FreshRecoveryAuthorization _blocked(
    RestoreCompensationGenerationComparison comparison,
    String summary,
  ) =>
      FreshRecoveryAuthorization(
        status: FreshRecoveryAuthorizationStatus.blocked,
        profileId: comparison.profileId,
        markerPath: comparison.markerPath,
        markerDigest: comparison.markerDigest,
        choice: null,
        selectedGeneration: null,
        summary: summary,
      );
}
