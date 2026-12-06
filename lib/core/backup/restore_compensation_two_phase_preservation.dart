import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import 'restore_compensation_generation_decision_planner.dart';

import '../profiles/profile_id.dart';
import 'restore_compensation_transaction_preflight.dart';

/// Immutable, read-only snapshot of the exact live artifacts to preserve
/// before any selected-generation installation could be considered.
class RestoreCompensationPreservationPlan {
  const RestoreCompensationPreservationPlan({
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.transactionFileName,
    required this.choice,
    required this.liveFingerprint,
    required this.preservedFingerprint,
    required this.planSha256,
  });

  final ProfileId profileId;
  final String markerPath;
  final String markerDigest;
  final String transactionFileName;
  final CompensationRecoveryGenerationChoice choice;
  final CompensationArtifactFingerprint liveFingerprint;
  final CompensationArtifactFingerprint preservedFingerprint;
  final String planSha256;
}

/// Phase-one builder. It only freezes the verified preflight facts into a
/// digest-bound plan. It performs no file operations.
class RestoreCompensationPreservationPlanBuilder {
  Future<RestoreCompensationPreservationPlan> build({
    required RestoreCompensationTransactionPreflightReport preflight,
  }) async {
    if (!preflight.verified ||
        preflight.profileId.trim().isEmpty ||
        preflight.markerPath.trim().isEmpty ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(preflight.markerDigest) ||
        preflight.transactionFileName.trim().isEmpty ||
        preflight.journalSnapshotCount != 1) {
      throw StateError('A verified initial transaction preflight is required.');
    }
    final canonical = jsonEncode({
      'profile_id': preflight.profileId,
      'marker_path': preflight.markerPath,
      'marker_sha256': preflight.markerDigest,
      'transaction_file': preflight.transactionFileName,
      'choice': preflight.choice.name,
      'live': _fingerprintJson(preflight.liveFingerprint),
      'preserved': _fingerprintJson(preflight.preservedFingerprint),
    });
    final digest = (await Sha256().hash(utf8.encode(canonical)))
        .bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return RestoreCompensationPreservationPlan(
      profileId: ProfileId(preflight.profileId),
      markerPath: preflight.markerPath,
      markerDigest: preflight.markerDigest,
      transactionFileName: preflight.transactionFileName,
      choice: preflight.choice,
      liveFingerprint: preflight.liveFingerprint,
      preservedFingerprint: preflight.preservedFingerprint,
      planSha256: digest,
    );
  }

  Map<String, Object?> _fingerprintJson(
    CompensationArtifactFingerprint value,
  ) =>
      {
        'database_path': value.databasePath,
        'database_length': value.databaseLength,
        'database_sha256': value.databaseSha256,
        'receipt_path': value.receiptDirectoryPath,
        'receipt_count': value.receiptFileCount,
        'receipt_bytes': value.receiptTotalBytes,
        'receipt_manifest_sha256': value.receiptManifestSha256,
      };
}

enum PreservationPhaseTwoStatus { authorizedForPreservationReview, blocked }

/// A short-lived authorization receipt for a later preservation executor.
/// It is not a file handle and cannot itself perform preservation.
class PreservationPhaseTwoAuthorization {
  const PreservationPhaseTwoAuthorization({
    required this.status,
    required this.planSha256,
    required this.summary,
  });

  final PreservationPhaseTwoStatus status;
  final String planSha256;
  final String summary;

  bool get canBeginPreservation =>
      status == PreservationPhaseTwoStatus.authorizedForPreservationReview;
  bool get canInstallSelectedGeneration => false;
  bool get canUnlockProfile => false;
  bool get canDeleteArtifacts => false;
}

/// Phase-two gate: exact typed phrase, explicit risk acknowledgement,
/// closed-database-session confirmation, and fresh read-only preflight must
/// all pass. The gate still authorizes preservation review only.
class RestoreCompensationTwoPhasePreservationGate {
  String requiredPhrase(RestoreCompensationPreservationPlan plan) =>
      'PRESERVE CURRENT DATA ${plan.profileId.value}';

  Future<PreservationPhaseTwoAuthorization> authorize({
    required RestoreCompensationPreservationPlan plan,
    required String typedConfirmation,
    required bool acknowledgeIrreversibleRisk,
    required Future<bool> Function() isDatabaseSessionClosed,
    required Future<RestoreCompensationTransactionPreflightReport> Function()
        revalidatePreflight,
    required Future<String> Function() readCurrentMarkerDigest,
  }) async {
    if (typedConfirmation != requiredPhrase(plan) ||
        !acknowledgeIrreversibleRisk) {
      return _blocked(
          plan, 'Exact confirmation and risk acknowledgement are required.');
    }
    try {
      if (!await isDatabaseSessionClosed()) {
        return _blocked(plan, 'The profile database session is still open.');
      }
      if (await readCurrentMarkerDigest() != plan.markerDigest) {
        return _blocked(
            plan, 'The recovery marker changed after plan creation.');
      }
      final current = await revalidatePreflight();
      if (!_matches(plan, current)) {
        return _blocked(plan,
            'Fresh preflight no longer matches the immutable preservation plan.');
      }
      return PreservationPhaseTwoAuthorization(
        status: PreservationPhaseTwoStatus.authorizedForPreservationReview,
        planSha256: plan.planSha256,
        summary:
            'Phase two passed. This receipt authorizes a separately implemented preservation step only. No file was copied, replaced, deleted, or unlocked.',
      );
    } catch (_) {
      return _blocked(plan, 'Fresh preservation checks failed closed.');
    }
  }

  bool _matches(
    RestoreCompensationPreservationPlan plan,
    RestoreCompensationTransactionPreflightReport current,
  ) =>
      current.verified &&
      current.profileId == plan.profileId.value &&
      current.markerPath == plan.markerPath &&
      current.markerDigest == plan.markerDigest &&
      current.transactionFileName == plan.transactionFileName &&
      current.choice == plan.choice &&
      current.journalSnapshotCount == 1 &&
      _same(current.liveFingerprint, plan.liveFingerprint) &&
      _same(current.preservedFingerprint, plan.preservedFingerprint);

  bool _same(
    CompensationArtifactFingerprint a,
    CompensationArtifactFingerprint b,
  ) =>
      a.databasePath == b.databasePath &&
      a.databaseLength == b.databaseLength &&
      a.databaseSha256 == b.databaseSha256 &&
      a.receiptDirectoryPath == b.receiptDirectoryPath &&
      a.receiptFileCount == b.receiptFileCount &&
      a.receiptTotalBytes == b.receiptTotalBytes &&
      a.receiptManifestSha256 == b.receiptManifestSha256;

  PreservationPhaseTwoAuthorization _blocked(
    RestoreCompensationPreservationPlan plan,
    String reason,
  ) =>
      PreservationPhaseTwoAuthorization(
        status: PreservationPhaseTwoStatus.blocked,
        planSha256: plan.planSha256,
        summary:
            '$reason No preservation or installation operation was authorized.',
      );
}
