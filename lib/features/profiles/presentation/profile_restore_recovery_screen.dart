import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/backup/backup_restore_crash_recovery.dart';
import '../../../core/database/sqlcipher_profile_database_factory.dart';
import '../../../core/backup/backup_restore_recovery_decision.dart';
import '../../../core/backup/restore_rollback_crypto_authenticator.dart';
import '../../../core/backup/restore_compensation_execution_approval.dart';
import '../../../core/backup/restore_compensation_rollback_readiness_verifier.dart';
import '../../../core/backup/restore_compensation_generation_authenticator.dart';
import '../../../core/backup/restore_compensation_generation_decision_planner.dart';
import '../../../core/backup/restore_compensation_canonical_profile_path_resolver.dart';
import '../../../core/backup/restore_compensation_preserved_artifact_authenticator.dart';
import '../../../core/backup/restore_compensation_preserved_recovery_readiness_reconciler.dart';
import '../../../core/backup/restore_compensation_selected_generation_installation_gate.dart';
import '../../../core/backup/restore_compensation_selected_generation_installation_protocol.dart';
import '../../../core/backup/restore_compensation_selected_generation_staging_orchestrator.dart';
import '../../../core/backup/restore_compensation_native_journal_preparation.dart';
import '../../../core/backup/restore_compensation_native_capabilities.dart';
import '../../../core/backup/restore_compensation_live_generation_preservation_executor.dart';
import '../../../core/backup/restore_compensation_two_phase_preservation.dart';
import '../../../core/backup/restore_compensation_transaction_preflight.dart';
import '../../../core/backup/restore_compensation_transaction_protocol.dart';
import '../../../core/backup/preserved_generation_authentication_audit.dart';
import '../../../core/backup/restore_rollback_executor.dart';
import '../../../core/backup/restore_recovery_marker_reconciler.dart';
import '../../../core/backup/verified_restore_cleanup_executor.dart';
import '../../../core/backup/profile_maintenance_coordinator.dart';
import '../../finance/data/encrypted_attachment_service.dart';
import '../../../core/profiles/profile_access_scope.dart';

class ProfileRestoreRecoveryScreen extends StatefulWidget {
  const ProfileRestoreRecoveryScreen({super.key});

  @override
  State<ProfileRestoreRecoveryScreen> createState() =>
      _ProfileRestoreRecoveryScreenState();
}

class _ProfileRestoreRecoveryScreenState
    extends State<ProfileRestoreRecoveryScreen> {
  bool _loading = false;
  String? _error;
  List<_RecoveryReview> _reviews = const [];
  List<RecoveryMarkerItem> _markers = const [];
  List<RestoreDatabaseFileArtifact> _databaseArtifacts = const [];
  List<RestoreDatabaseArtifactLayoutSnapshot> _databaseArtifactLayouts = const [];
  final Map<String, RestoreRollbackAuthenticationReport> _preservedReports = {};
  final Map<String, PreservedGenerationAuditIntegrityReport>
      _auditIntegrityReports = {};
  final Map<String, RollbackReadinessEvidence> _rollbackReadinessReports = {};
  final Map<String, RestoreCompensationGenerationComparison>
      _compensationComparisons = {};
  final Map<String, NativeJournalPreparationReport> _journalPreparationReports =
      {};
  final Map<String, RestoreCompensationTransactionPreflightReport>
      _preflightReports = {};
  final Map<String, PreservedLiveGenerationArtifacts> _preservationReports = {};
  final Map<String, PreservedRecoveryReadinessReport> _preservedReadinessReports = {};
  final Map<String, SelectedGenerationStagingOrchestrationReport> _selectedStagingReports = {};
  List<_CompensationJournalReview> _compensationJournalReviews = const [];

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _error = null;
      _reviews = const [];
      _databaseArtifacts = const [];
      _databaseArtifactLayouts = const [];
      _preservedReports.clear();
      _auditIntegrityReports.clear();
      _rollbackReadinessReports.clear();
      _compensationComparisons.clear();
      _journalPreparationReports.clear();
      _preflightReports.clear();
      _preservationReports.clear();
      _preservedReadinessReports.clear();
      _selectedStagingReports.clear();
      _compensationJournalReviews = const [];
    });
    try {
      final scope = ProfileAccessScope.of(context);
      final stagingRoot = await getTemporaryDirectory();
      final documents = await getApplicationDocumentsDirectory();
      final items = await BackupRestoreCrashRecovery(
        databaseFactory: scope.databaseFactory,
      ).inspect(
        stagingRoot: stagingRoot,
        documentsDirectory: documents,
      );
      final databaseArtifacts =
          await scope.databaseFactory.inspectRestoreArtifacts();
      final databaseRoot = await cipher.getDatabasesPath();
      final databaseArtifactLayouts = <RestoreDatabaseArtifactLayoutSnapshot>[];
      for (final artifact in databaseArtifacts) {
        databaseArtifactLayouts.add(
          await SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreLayoutInDirectory(
            Directory(databaseRoot),
            artifact.profileId,
          ),
        );
      }
      final markerItems = await RestoreRecoveryMarkerReconciler().inspect(
        stagingRoot: stagingRoot,
        documentsDirectory: documents,
      );
      final compensationJournals =
          await _inspectCompensationTransactionJournals();
      final planner = RestoreRecoveryDecisionPlanner();
      final reviews = <_RecoveryReview>[];
      for (final item in items) {
        final keep = await planner.plan(
          item: item,
          choice: RestoreRecoveryChoice.keepCurrentGeneration,
          stagingRoot: stagingRoot,
          documentsDirectory: documents,
        );
        final previous = await planner.plan(
          item: item,
          choice: RestoreRecoveryChoice.restorePreviousGeneration,
          stagingRoot: stagingRoot,
          documentsDirectory: documents,
        );
        reviews.add(_RecoveryReview(
          item: item,
          keepCurrent: keep,
          restorePrevious: previous,
        ));
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _reviews = reviews;
        _markers = markerItems;
        _databaseArtifacts = databaseArtifacts;
        _databaseArtifactLayouts = List.unmodifiable(databaseArtifactLayouts);
        _compensationJournalReviews = compensationJournals;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not inspect restore recovery files: $error';
      });
    }
  }

  Future<List<_CompensationJournalReview>>
      _inspectCompensationTransactionJournals() async {
    try {
      final stagingPath = await RestoreCompensationNativeCapabilityProbe()
          .getStagingDirectoryPath();
      if (stagingPath == null || stagingPath.trim().isEmpty) {
        return const [];
      }
      final staging = Directory(stagingPath);
      if (await FileSystemEntity.type(
            staging.path,
            followLinks: false,
          ) !=
          FileSystemEntityType.directory) {
        return const [
          _CompensationJournalReview(
            fileName: 'Native staging directory',
            profileId: 'Unknown',
            snapshotCount: 0,
            phase: 'Unavailable',
            inFlightOperation: null,
            manualReviewRequired: true,
          ),
        ];
      }

      final reviews = <_CompensationJournalReview>[];
      final journalName = RegExp(
        r'^recovery_[A-Za-z0-9_-]{1,80}\.txn\.jsonl$',
      );
      await for (final entity in staging.list(followLinks: false)) {
        final name = p.basename(entity.path);
        if (!journalName.hasMatch(name)) continue;
        if (await FileSystemEntity.type(
              entity.path,
              followLinks: false,
            ) !=
            FileSystemEntityType.file) {
          reviews.add(_CompensationJournalReview(
            fileName: name,
            profileId: 'Unknown',
            snapshotCount: 0,
            phase: 'Unsafe filesystem entry',
            inFlightOperation: null,
            manualReviewRequired: true,
          ));
          continue;
        }
        try {
          final snapshots =
              await NativeDurableCompensationTransactionJournalStore(
            transactionFileName: name,
          ).readSnapshots();
          if (snapshots.isEmpty) {
            throw const FormatException('Empty journal.');
          }
          final latest = snapshots.last;
          reviews.add(_CompensationJournalReview(
            fileName: name,
            profileId: latest.profileId.value,
            snapshotCount: snapshots.length,
            phase: latest.phase.name,
            inFlightOperation: latest.inFlightOperation?.name,
            manualReviewRequired: true,
          ));
        } catch (_) {
          reviews.add(_CompensationJournalReview(
            fileName: name,
            profileId: 'Unknown',
            snapshotCount: 0,
            phase: 'Unreadable or invalid',
            inFlightOperation: null,
            manualReviewRequired: true,
          ));
        }
      }
      reviews.sort((a, b) => a.fileName.compareTo(b.fileName));
      return List.unmodifiable(reviews);
    } catch (_) {
      // An unavailable native bridge must not prevent the ordinary restore
      // recovery scanner from displaying its independently discovered items.
      return const [
        _CompensationJournalReview(
          fileName: 'Native journal index',
          profileId: 'Unknown',
          snapshotCount: 0,
          phase: 'Unavailable',
          inFlightOperation: null,
          manualReviewRequired: true,
        ),
      ];
    }
  }

  Future<String?> _requestMasterPassword() async {
    final controller = TextEditingController();
    var obscure = true;
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Verify master password'),
          content: TextField(
            controller: controller,
            autofocus: true,
            obscureText: obscure,
            decoration: InputDecoration(
              labelText: 'Master password',
              suffixIcon: IconButton(
                onPressed: () => setDialogState(() => obscure = !obscure),
                icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
              ),
            ),
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _verifyRollbackReadiness(RecoveryMarkerItem marker) async {
    if (_loading) return;
    final password = await _requestMasterPassword();
    if (password == null || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    List<int>? databaseKey;
    List<int>? receiptKey;
    try {
      final scope = ProfileAccessScope.of(context);
      if (scope.databaseSession.activeProfileId != marker.profileId) {
        throw StateError(
            'Select and unlock this profile before checking rollback readiness.');
      }
      if (!await scope.credentials.verify(password)) {
        throw StateError('Master password verification failed.');
      }
      databaseKey =
          List<int>.from(await scope.databaseKeyEnvelopes.unwrapDatabaseKey(
        profileId: marker.profileId,
        verifiedMasterPassword: password,
      ));
      receiptKey = List<int>.from(
        await EncryptedAttachmentService(profileId: marker.profileId)
            .readStoredKeyForRestore(),
      );
      final documents = await getApplicationDocumentsDirectory();
      final stagingRoot = await getTemporaryDirectory();
      final databaseRoot = await cipher.getDatabasesPath();
      final databasePath =
          p.join(databaseRoot, 'p_${marker.profileId.value}.db');
      final receiptPath = p.join(
        documents.path,
        'private_receipts',
        marker.profileId.value,
      );
      final markerFile = File(marker.markerPath);
      final markerType = await FileSystemEntity.type(
        markerFile.path,
        followLinks: false,
      );
      if (markerType != FileSystemEntityType.file) {
        throw StateError('Recovery marker is not a regular file.');
      }
      final markerDigest = (await Sha256().hash(await markerFile.readAsBytes()))
          .bytes
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join();
      final evidence =
          await RestoreCompensationRollbackReadinessVerifier().verify(
        profileId: marker.profileId,
        markerPath: marker.markerPath,
        expectedMarkerDigest: markerDigest,
        databasePath: databasePath,
        receiptDirectoryPath: receiptPath,
        stagingRoot: stagingRoot,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      );
      if (!mounted) return;
      setState(() {
        _rollbackReadinessReports[marker.markerPath] = evidence;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Rollback readiness check failed: $error. No files were changed.';
      });
    } finally {
      databaseKey?.fillRange(0, databaseKey.length, 0);
      receiptKey?.fillRange(0, receiptKey.length, 0);
    }
  }

  Future<void> _reviewCompensationGeneration(RecoveryMarkerItem marker) async {
    if (_loading ||
        marker.status != RecoveryMarkerStatus.compensationNeedsManualReview) {
      return;
    }
    final password = await _requestMasterPassword();
    if (password == null || !mounted) return;

    setState(() {
      _loading = true;
      _error = null;
      _compensationComparisons.remove(marker.markerPath);
      _journalPreparationReports.remove(marker.markerPath);
      _preflightReports.remove(marker.markerPath);
      _preservationReports.remove(marker.markerPath);
      _preservedReadinessReports.remove(marker.markerPath);
      _selectedStagingReports.remove(marker.markerPath);
    });

    List<int>? databaseKey;
    List<int>? receiptKey;
    try {
      final scope = ProfileAccessScope.of(context);
      if (scope.databaseSession.activeProfileId != marker.profileId) {
        throw StateError(
          'Select and unlock this profile before reviewing its compensation journal.',
        );
      }
      if (!await scope.credentials.verify(password)) {
        throw StateError('Master password verification failed.');
      }
      databaseKey = List<int>.from(
        await scope.databaseKeyEnvelopes.unwrapDatabaseKey(
          profileId: marker.profileId,
          verifiedMasterPassword: password,
        ),
      );
      receiptKey = List<int>.from(
        await EncryptedAttachmentService(profileId: marker.profileId)
            .readStoredKeyForRestore(),
      );

      final stagingRoot = await getTemporaryDirectory();
      final documents = await getApplicationDocumentsDirectory();
      final authenticator = RestoreCompensationGenerationAuthenticator(
        databasePathResolver: (profileId) async => p.join(
          await cipher.getDatabasesPath(),
          'p_${profileId.value}.db',
        ),
      );
      Future<List<CompensationGenerationAuthentication>> authenticate() =>
          authenticator.authenticateCandidates(
            item: marker,
            stagingRoot: stagingRoot,
            documentsDirectory: documents,
            databaseKey: databaseKey!,
            receiptKey: receiptKey!,
          );
      Future<String> readDigest(String markerPath) async {
        final type = await FileSystemEntity.type(
          markerPath,
          followLinks: false,
        );
        if (type != FileSystemEntityType.file) {
          throw StateError('Compensation journal is not a regular file.');
        }
        final file = File(markerPath);
        final bytes = await file.openRead(0, 64 * 1024 + 1).fold<List<int>>(
          <int>[],
          (all, chunk) => all..addAll(chunk),
        );
        if (bytes.length > 64 * 1024) {
          throw StateError('Compensation journal exceeds the 64 KiB limit.');
        }
        return (await Sha256().hash(bytes))
            .bytes
            .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
            .join();
      }

      final candidates = await authenticate();
      final comparison = RestoreCompensationGenerationDecisionPlanner().compare(
        expectedProfileId: marker.profileId,
        markerPath: marker.markerPath,
        candidates: candidates,
      );
      if (!mounted) return;
      setState(() {
        _compensationComparisons[marker.markerPath] = comparison;
        _loading = false;
      });

      if (!comparison.requiresExplicitUserChoice ||
          comparison.authenticatedChoices.isEmpty) {
        return;
      }

      final selected = await showDialog<CompensationRecoveryGenerationChoice>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          CompensationRecoveryGenerationChoice? choice;
          return StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('Choose authenticated generation'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(comparison.summary),
                    const SizedBox(height: 12),
                    for (final candidate in candidates) ...[
                      Text(
                        candidate.kind ==
                                CompensationGenerationKind.liveGeneration
                            ? 'Live generation'
                            : 'Preserved current generation',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text('Status: ${candidate.status.name}'),
                      Text(candidate.summary),
                      if (candidate.fullyAuthenticated)
                        RadioListTile<CompensationRecoveryGenerationChoice>(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            candidate.kind ==
                                    CompensationGenerationKind.liveGeneration
                                ? 'Select live generation'
                                : 'Select preserved current generation',
                          ),
                          value: candidate.kind ==
                                  CompensationGenerationKind.liveGeneration
                              ? CompensationRecoveryGenerationChoice
                                  .liveGeneration
                              : CompensationRecoveryGenerationChoice
                                  .preservedCurrentGeneration,
                          groupValue: choice,
                          onChanged: (value) =>
                              setDialogState(() => choice = value),
                        ),
                      const SizedBox(height: 8),
                    ],
                    if (comparison.countDifferences.isNotEmpty) ...[
                      const Divider(),
                      const Text(
                        'Table row counts (informational only)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      for (final entry in comparison.countDifferences.entries)
                        Text(
                          '${entry.key}: live ${entry.value.liveCount ?? 'N/A'} / preserved ${entry.value.preservedCurrentCount ?? 'N/A'}',
                        ),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      'Choosing a generation does not restore it or unlock the profile. Both candidates will be authenticated again before a durable journal is prepared.',
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: choice == null
                      ? null
                      : () => Navigator.of(dialogContext).pop(choice),
                  child: const Text('Continue with selection'),
                ),
              ],
            ),
          );
        },
      );
      if (selected == null || !mounted) return;

      setState(() => _loading = true);
      final coordinator = FreshAuthorizedNativeJournalPreparationCoordinator(
        readCurrentMarkerDigest: readDigest,
        authenticateCandidates: authenticate,
      );
      final fileToken = DateTime.now().toUtc().microsecondsSinceEpoch;
      final report = await coordinator.authorizeAndPrepare(
        reviewedComparison: comparison,
        explicitChoice: selected,
        transactionFileName: 'recovery_$fileToken.txn.jsonl',
      );
      if (!report.verified) {
        throw StateError(
            'Native journal preparation report did not pass verification.');
      }
      if (mounted) {
        setState(() {
          _journalPreparationReports[marker.markerPath] = report;
        });
      }
      final preflight = await RestoreCompensationTransactionPreflight().verify(
        preparation: report,
        expectedMarkerDigest: comparison.markerDigest,
        explicitChoice: selected,
        candidates: candidates,
      );
      if (!preflight.verified) {
        throw StateError('Transaction preflight did not pass verification.');
      }
      if (!mounted) return;
      setState(() {
        _journalPreparationReports[marker.markerPath] = report;
        _preflightReports[marker.markerPath] = preflight;
      });

      // Phase one freezes the reviewed, profile-bound candidate fingerprints.
      final preservationPlan =
          await RestoreCompensationPreservationPlanBuilder().build(
        preflight: preflight,
      );
      final confirmationController = TextEditingController();
      var acknowledgeRisk = false;
      final confirmation = await showDialog<(String, bool)>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Preserve current generation'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'This step copies the current encrypted database and receipt files into separate app-private recovery staging files. It does not install the selected generation, replace canonical files, unlock the profile, or delete recovery data.',
                  ),
                  const SizedBox(height: 12),
                  const Text('Type this exact confirmation phrase:'),
                  SelectableText(
                    'PRESERVE CURRENT DATA ${marker.profileId.value}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextField(
                    controller: confirmationController,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Confirmation phrase',
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: acknowledgeRisk,
                    onChanged: (value) => setDialogState(
                      () => acknowledgeRisk = value ?? false,
                    ),
                    title: const Text(
                      'I understand this creates recovery copies and may leave artifacts for manual review if interrupted.',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: acknowledgeRisk &&
                        confirmationController.text ==
                            'PRESERVE CURRENT DATA ${marker.profileId.value}'
                    ? () => Navigator.of(dialogContext).pop((
                          confirmationController.text,
                          acknowledgeRisk,
                        ))
                    : null,
                child: const Text('Preserve current data'),
              ),
            ],
          ),
        ),
      );
      confirmationController.dispose();
      if (confirmation == null || !mounted) {
        if (mounted) setState(() => _loading = false);
        return;
      }

      // Close every database handle before the phase-two fresh preflight.
      await scope.databaseSession.closeAll();
      if (scope.databaseSession.openProfileIds.isNotEmpty) {
        throw StateError(
          'A database session remains open. Live-generation preservation was blocked.',
        );
      }

      final preservationGate = RestoreCompensationTwoPhasePreservationGate();
      final preservationAuthorization = await preservationGate.authorize(
        plan: preservationPlan,
        typedConfirmation: confirmation.$1,
        acknowledgeIrreversibleRisk: confirmation.$2,
        isDatabaseSessionClosed: () async =>
            scope.databaseSession.openProfileIds.isEmpty,
        readCurrentMarkerDigest: () => readDigest(marker.markerPath),
        revalidatePreflight: () async {
          final freshCandidates = await authenticate();
          return RestoreCompensationTransactionPreflight().verify(
            preparation: report,
            expectedMarkerDigest: comparison.markerDigest,
            explicitChoice: selected,
            candidates: freshCandidates,
          );
        },
      );
      if (!preservationAuthorization.canBeginPreservation) {
        throw StateError(preservationAuthorization.summary);
      }
      if (await readDigest(marker.markerPath) !=
          preservationPlan.markerDigest) {
        throw StateError(
            'Recovery marker changed immediately before preservation.');
      }

      final journalStore = NativeDurableCompensationTransactionJournalStore(
        transactionFileName: report.transactionFileName,
      );
      final preflightReader = RestoreCompensationTransactionPreflight();
      final preservedArtifacts =
          await RestoreCompensationLiveGenerationPreservationExecutor()
              .preserve(
        plan: preservationPlan,
        authorization: preservationAuthorization,
        journalStore: journalStore,
        isDatabaseSessionClosed: () async =>
            scope.databaseSession.openProfileIds.isEmpty,
        revalidateLiveFingerprint: () => preflightReader.fingerprintGeneration(
          databasePath: preservationPlan.liveFingerprint.databasePath,
          receiptDirectoryPath:
              preservationPlan.liveFingerprint.receiptDirectoryPath,
        ),
      );
      final journalSnapshots = await journalStore.readSnapshots();
      if (journalSnapshots.length != 5 ||
          journalSnapshots.last.phase !=
              CompensationTransactionPhase.liveReceiptsPreserved ||
          journalSnapshots.last.inFlightOperation != null ||
          journalSnapshots.last.completedOperations.length != 2) {
        throw StateError(
          'Preservation journal read-back did not reach the exact five-snapshot completion state. Keep all recovery artifacts for manual review.',
        );
      }
      // Authenticate the newly preserved live-generation copies and reconcile
      // them against the immutable plan and the complete five-snapshot journal.
      final preservedAuthentication =
          await RestoreCompensationPreservedArtifactAuthenticator().authenticate(
        artifacts: preservedArtifacts,
        extractionParent: stagingRoot,
        databaseKey: databaseKey!,
        receiptKey: receiptKey!,
      );
      final readiness =
          RestoreCompensationPreservedRecoveryReadinessReconciler().reconcile(
        plan: preservationPlan,
        preservedArtifacts: preservedArtifacts,
        authentication: preservedAuthentication,
        journalSnapshots: journalSnapshots,
      );
      if (readiness.status !=
          PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated) {
        throw StateError(
          'Preserved-generation readiness reconciliation failed: ${readiness.reasons.join(' ')}',
        );
      }
      if (!mounted) return;
      setState(() {
        _journalPreparationReports[marker.markerPath] = report;
        _preflightReports[marker.markerPath] = preflight;
        _preservationReports[marker.markerPath] = preservedArtifacts;
        _preservedReadinessReports[marker.markerPath] = readiness;
      });

      // Re-authenticate the exact choice after preservation. The user must
      // explicitly authorize protocol preparation before selected staging.
      final postPreservationCandidates = await authenticate();
      final selectedKind = selected ==
              CompensationRecoveryGenerationChoice.liveGeneration
          ? CompensationGenerationKind.liveGeneration
          : CompensationGenerationKind.preservedCurrentGeneration;
      final selectedAuthentication = postPreservationCandidates.singleWhere(
        (candidate) => candidate.kind == selectedKind,
      );
      if (!selectedAuthentication.fullyAuthenticated ||
          selectedAuthentication.databasePath == null ||
          selectedAuthentication.receiptDirectoryPath == null) {
        throw StateError(
          'The explicitly selected generation did not pass fresh authentication after preservation.',
        );
      }

      final selectedGate = RestoreCompensationSelectedGenerationInstallationGate();
      final requiredInstallPhrase =
          selectedGate.requiredPhrase(marker.profileId);
      final installConfirmationController = TextEditingController();
      var acknowledgeInstallRisk = false;
      final installConfirmation = await showDialog<(String, bool)>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Authorize selected-generation staging'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(readiness.reasons.last),
                  const SizedBox(height: 12),
                  const Text(
                    'This authorization only prepares the selected-generation installation protocol and creates verified private staging copies. It does not replace canonical files, append the installation journal, roll back, unlock the profile, or delete artifacts.',
                  ),
                  const SizedBox(height: 12),
                  const Text('Type this exact confirmation phrase:'),
                  SelectableText(
                    requiredInstallPhrase,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextField(
                    controller: installConfirmationController,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Confirmation phrase',
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: acknowledgeInstallRisk,
                    onChanged: (value) => setDialogState(
                      () => acknowledgeInstallRisk = value ?? false,
                    ),
                    title: const Text(
                      'I understand this is preparation and staging only, not restoration.',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: acknowledgeInstallRisk &&
                        installConfirmationController.text ==
                            requiredInstallPhrase
                    ? () => Navigator.of(dialogContext).pop((
                          installConfirmationController.text,
                          acknowledgeInstallRisk,
                        ))
                    : null,
                child: const Text('Authorize staging only'),
              ),
            ],
          ),
        ),
      );
      installConfirmationController.dispose();
      if (installConfirmation == null || !mounted) {
        if (mounted) setState(() => _loading = false);
        return;
      }

      SelectedGenerationInstallationFreshEvidence? freshEvidence;
      List<CompensationTransactionJournal>? freshJournalSnapshots;
      final selectedAuthorization = await selectedGate.authorize(
        plan: preservationPlan,
        readiness: readiness,
        selectedGeneration: selectedAuthentication,
        typedConfirmation: installConfirmation.$1,
        acknowledgeIrreversibleRisk: installConfirmation.$2,
        isDatabaseSessionClosed: () async =>
            scope.databaseSession.openProfileIds.isEmpty,
        revalidateSelectedGeneration: () async {
          final latestJournalSnapshots = await journalStore.readSnapshots();
          final recheckParent = Directory(
            p.join(stagingRoot.path, 'readiness_recheck_$fileToken'),
          );
          if (await FileSystemEntity.type(
                recheckParent.path,
                followLinks: false,
              ) !=
              FileSystemEntityType.notFound) {
            throw StateError(
              'Fresh readiness evidence directory already exists; preserve it for manual review.',
            );
          }
          await recheckParent.create(recursive: false);
          final latestPreservedAuthentication =
              await RestoreCompensationPreservedArtifactAuthenticator()
                  .authenticate(
            artifacts: preservedArtifacts,
            extractionParent: recheckParent,
            databaseKey: databaseKey!,
            receiptKey: receiptKey!,
          );
          final latestReadiness =
              RestoreCompensationPreservedRecoveryReadinessReconciler()
                  .reconcile(
            plan: preservationPlan,
            preservedArtifacts: preservedArtifacts,
            authentication: latestPreservedAuthentication,
            journalSnapshots: latestJournalSnapshots,
          );
          if (latestReadiness.status !=
              PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated) {
            throw StateError(
              'Fresh preserved-generation readiness failed: ${latestReadiness.reasons.join(' ')}',
            );
          }

          final freshCandidates = await authenticate();
          final freshSelected = freshCandidates.singleWhere(
            (candidate) => candidate.kind == selectedKind,
          );
          if (!freshSelected.fullyAuthenticated ||
              freshSelected.databasePath == null ||
              freshSelected.receiptDirectoryPath == null) {
            throw StateError('Fresh selected-generation authentication failed.');
          }
          final freshFingerprint = await preflightReader.fingerprintGeneration(
            databasePath: freshSelected.databasePath!,
            receiptDirectoryPath: freshSelected.receiptDirectoryPath!,
          );
          final evidence = SelectedGenerationInstallationFreshEvidence(
            readiness: latestReadiness,
            selectedGeneration: freshSelected,
            selectedFingerprint: freshFingerprint,
          );
          freshJournalSnapshots = latestJournalSnapshots;
          freshEvidence = evidence;
          return evidence;
        },
      );
      if (!selectedAuthorization.canPrepareInstallationProtocol ||
          freshEvidence == null ||
          freshJournalSnapshots == null) {
        throw StateError(selectedAuthorization.summary);
      }

      final installationPlan =
          await RestoreCompensationSelectedGenerationInstallationProtocol()
              .prepare(
        preservationPlan: preservationPlan,
        authorization: selectedAuthorization,
        freshEvidence: freshEvidence!,
        journalSnapshots: freshJournalSnapshots!,
      );
      final selectedDatabase = File(installationPlan.sourceDatabasePath);
      final selectedReceipts =
          Directory(installationPlan.sourceReceiptDirectoryPath);
      final stagingOrchestrator =
          RestoreCompensationSelectedGenerationStagingOrchestrator(
        nativeProbe: RestoreCompensationNativeCapabilityProbe(),
        pathResolver: RestoreCompensationCanonicalProfilePathResolver(
          databaseFactory: scope.databaseFactory,
        ),
      );
      final stagingReport = await stagingOrchestrator.stageAndBind(
        plan: installationPlan,
        readiness: freshEvidence!.readiness,
        journalSnapshots: freshJournalSnapshots!,
        selectedDatabase: selectedDatabase,
        selectedReceiptDirectory: selectedReceipts,
        stagingToken: 'selected_stage_$fileToken',
      );
      if (!stagingReport.verified) {
        throw StateError(
          'Selected-generation staging orchestration did not produce verified evidence.',
        );
      }

      if (!mounted) return;
      setState(() {
        _journalPreparationReports[marker.markerPath] = report;
        _preflightReports[marker.markerPath] = preflight;
        _preservationReports[marker.markerPath] = preservedArtifacts;
        _preservedReadinessReports[marker.markerPath] = freshEvidence!.readiness;
        _selectedStagingReports[marker.markerPath] = stagingReport;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Generation review or preservation failed: $error. Canonical database and receipt files were not replaced. If staging began, retain all journal and staging artifacts for manual review.';
      });
    } finally {
      databaseKey?.fillRange(0, databaseKey.length, 0);
      receiptKey?.fillRange(0, receiptKey.length, 0);
    }
  }

  Future<void> _recoverPreviousGeneration(_RecoveryReview review) async {
    if (_loading) return;
    final item = review.item;
    final scope = ProfileAccessScope.of(context);
    List<RestoreDatabaseFileArtifact> fileArtifacts;
    try {
      fileArtifacts = await scope.databaseFactory.inspectRestoreArtifacts();
    } catch (error) {
      if (mounted) {
        setState(() => _error =
            'Could not verify file-level restore artifacts. Recovery is blocked: $error');
      }
      return;
    }
    if (!mounted) return;
    if (fileArtifacts.any((artifact) => artifact.profileId == item.profileId)) {
      if (mounted) {
        setState(() => _error =
            'This profile has file-level restore artifacts. The previous-generation action is blocked until a dedicated file-level recovery procedure is available. Preserve every artifact.');
      }
      return;
    }
    if (!review.restorePrevious.canProceed ||
        item.status != RestoreRecoveryStatus.journalNeedsManualRecovery ||
        item.hadDatabase != true) {
      setState(() => _error =
          'Previous-generation recovery is not eligible for this journal.');
      return;
    }

    final password = await _requestMasterPassword();
    if (password == null || !mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    List<int>? databaseKey;
    List<int>? receiptKey;
    try {
      if (scope.databaseSession.activeProfileId != item.profileId) {
        throw StateError(
          'Select and unlock this profile before recovering its previous generation.',
        );
      }
      if (!await scope.credentials.verify(password)) {
        throw StateError('Master password verification failed.');
      }

      final currentItems = await BackupRestoreCrashRecovery(
        databaseFactory: scope.databaseFactory,
      ).inspect(
        stagingRoot: await getTemporaryDirectory(),
        documentsDirectory: await getApplicationDocumentsDirectory(),
      );
      final current = currentItems
          .where(
            (candidate) => candidate.profileId == item.profileId,
          )
          .toList();
      if (current.length != 1 ||
          current.single.journalPath != item.journalPath ||
          current.single.rollbackDatabasePath != item.rollbackDatabasePath ||
          current.single.rollbackReceiptsPath != item.rollbackReceiptsPath ||
          current.single.phase != item.phase) {
        throw StateError(
            'Recovery journal changed after the screen was scanned. Rescan before continuing.');
      }

      databaseKey =
          List<int>.from(await scope.databaseKeyEnvelopes.unwrapDatabaseKey(
        profileId: item.profileId,
        verifiedMasterPassword: password,
      ));
      receiptKey = List<int>.from(
        await EncryptedAttachmentService(profileId: item.profileId)
            .readStoredKeyForRestore(),
      );

      final authenticator = RestoreRollbackCryptoAuthenticator();
      final rollbackReport = await authenticator.authenticate(
        expectedProfileId: item.profileId,
        rollbackDatabasePath: item.rollbackDatabasePath!,
        rollbackReceiptDirectoryPath: item.rollbackReceiptsPath!,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      );
      if (!rollbackReport.fullyAuthenticated ||
          rollbackReport.profileId != item.profileId) {
        throw StateError(
            'Previous database and receipts did not pass full cryptographic authentication.');
      }

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Restore previous generation?'),
          content: Text(
            'The previous generation passed SQLCipher integrity, foreign-key and receipt authentication checks.\n\n'
            'Profile: ${item.profileId.value}\n'
            'Authenticated receipts: ${rollbackReport.authenticatedReceiptCount}/${rollbackReport.attachmentCount}\n\n'
            'The current generation will be preserved where possible. Continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Restore previous generation'),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      if (!mounted) return;

      await scope.databaseSession.closeAll();
      if (scope.databaseSession.openProfileIds.isNotEmpty) {
        throw StateError(
            'A profile database session is still open. Recovery was stopped.');
      }

      // Re-inspect after closing handles, then require the same journal and
      // artifact state before the executor moves any files.
      final finalItems = await BackupRestoreCrashRecovery(
        databaseFactory: scope.databaseFactory,
      ).inspect(
        stagingRoot: await getTemporaryDirectory(),
        documentsDirectory: await getApplicationDocumentsDirectory(),
      );
      final finalMatches = finalItems
          .where(
            (candidate) => candidate.profileId == item.profileId,
          )
          .toList();
      if (finalMatches.length != 1 ||
          finalMatches.single.journalPath != item.journalPath ||
          finalMatches.single.databaseRollbackExists !=
              item.databaseRollbackExists ||
          finalMatches.single.receiptRollbackExists !=
              item.receiptRollbackExists ||
          finalMatches.single.databaseExists != item.databaseExists ||
          finalMatches.single.liveReceiptDirectoryExists !=
              item.liveReceiptDirectoryExists) {
        throw StateError(
            'Recovery artifacts changed before execution. No recovery files were moved.');
      }

      final remainingFileArtifacts =
          await scope.databaseFactory.inspectRestoreArtifacts();
      if (remainingFileArtifacts
          .any((artifact) => artifact.profileId == item.profileId)) {
        throw StateError(
          'File-level restore artifacts appeared before rollback execution. No rollback files were moved.',
        );
      }

      final result = await RestoreRollbackExecutor(
        databaseFactory: scope.databaseFactory,
        authenticator: authenticator,
      ).rollback(
        recoveryItem: finalMatches.single,
        stagingRoot: await getTemporaryDirectory(),
        documentsDirectory: await getApplicationDocumentsDirectory(),
        databaseKey: databaseKey,
        receiptKey: receiptKey,
        authenticatedRollback: rollbackReport,
        userExplicitlyConfirmed: true,
      );

      // Reopen only after the executor has verified the installed previous
      // generation and written its recovery marker.
      await scope.databaseSession.openProfile(
        profileId: item.profileId,
        masterPassword: password,
      );

      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Previous generation restored and verified. Recovery marker: ${result.recoveryMarkerPath}',
          ),
        ),
      );
      await _scan();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Recovery did not complete: $error. Preserve all recovery files and review the journal before retrying.';
      });
    } finally {
      databaseKey?.fillRange(0, databaseKey.length, 0);
      receiptKey?.fillRange(0, receiptKey.length, 0);
    }
  }

  Future<void> _authenticatePreservedGeneration(
    RecoveryMarkerItem marker,
  ) async {
    if (_loading ||
        marker.status != RecoveryMarkerStatus.cleanupCompleted ||
        marker.preservedCurrentDatabasePath == null ||
        marker.preservedCurrentReceiptsPath == null) {
      setState(() => _error =
          'This marker does not contain both preserved current-generation artifacts.');
      return;
    }

    final password = await _requestMasterPassword();
    if (password == null || !mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    List<int>? databaseKey;
    List<int>? receiptKey;
    try {
      final scope = ProfileAccessScope.of(context);
      if (scope.databaseSession.activeProfileId != marker.profileId) {
        throw StateError(
          'Select and unlock this profile before verifying its preserved generation.',
        );
      }
      if (!await scope.credentials.verify(password)) {
        throw StateError('Master password verification failed.');
      }

      final stagingRoot = await getTemporaryDirectory();
      final documents = await getApplicationDocumentsDirectory();
      final freshMarkers = await RestoreRecoveryMarkerReconciler().inspect(
        stagingRoot: stagingRoot,
        documentsDirectory: documents,
      );
      final matches = freshMarkers
          .where(
            (candidate) => candidate.markerPath == marker.markerPath,
          )
          .toList();
      if (matches.length != 1 ||
          matches.single.status != RecoveryMarkerStatus.cleanupCompleted ||
          matches.single.profileId != marker.profileId ||
          matches.single.preservedCurrentDatabasePath !=
              marker.preservedCurrentDatabasePath ||
          matches.single.preservedCurrentReceiptsPath !=
              marker.preservedCurrentReceiptsPath) {
        throw StateError(
          'Recovery marker or preserved artifact paths changed. Rescan before verification.',
        );
      }

      final dbType = await FileSystemEntity.type(
        marker.preservedCurrentDatabasePath!,
        followLinks: false,
      );
      final receiptsType = await FileSystemEntity.type(
        marker.preservedCurrentReceiptsPath!,
        followLinks: false,
      );
      if (dbType != FileSystemEntityType.file ||
          receiptsType != FileSystemEntityType.directory) {
        throw StateError(
          'Preserved database and receipts must be regular filesystem objects, not links or special entries.',
        );
      }

      databaseKey = List<int>.from(
        await scope.databaseKeyEnvelopes.unwrapDatabaseKey(
          profileId: marker.profileId,
          verifiedMasterPassword: password,
        ),
      );
      receiptKey = List<int>.from(
        await EncryptedAttachmentService(profileId: marker.profileId)
            .readStoredKeyForRestore(),
      );

      final report = await RestoreRollbackCryptoAuthenticator().authenticate(
        expectedProfileId: marker.profileId,
        rollbackDatabasePath: marker.preservedCurrentDatabasePath!,
        rollbackReceiptDirectoryPath: marker.preservedCurrentReceiptsPath!,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      );

      if (!report.fullyAuthenticated ||
          report.profileId != marker.profileId ||
          report.attachmentCount != report.authenticatedReceiptCount) {
        throw StateError(
          'Preserved current-generation database or one or more receipts failed cryptographic authentication.',
        );
      }

      final auditFile = await PreservedGenerationAuthenticationAudit(
        documentsDirectory: documents,
        lockDirectory: Directory(
          '${documents.path}/private_restore_maintenance_locks',
        ),
      ).recordSuccessfulAuthentication(
        markerFileName: marker.markerPath.split(Platform.pathSeparator).last,
        profileId: marker.profileId,
        authenticatedAtUtc: DateTime.now().toUtc(),
        report: report,
      );

      if (!mounted) return;
      setState(() {
        _loading = false;
        _preservedReports[marker.markerPath] = report;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Preserved generation authenticated and audit record saved (${auditFile.uri.pathSegments.last}): ${report.authenticatedReceiptCount}/${report.attachmentCount} receipts.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Preserved generation verification failed: $error. Keep all preserved files unchanged.';
        _preservedReports.remove(marker.markerPath);
      });
    } finally {
      databaseKey?.fillRange(0, databaseKey.length, 0);
      receiptKey?.fillRange(0, receiptKey.length, 0);
    }
  }

  Future<void> _verifyPreservedAuditLog(RecoveryMarkerItem marker) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final documents = await getApplicationDocumentsDirectory();
      final auditFile = File(
        '${documents.path}/private_restore_audit/profile_${marker.profileId.value}.jsonl',
      );
      final report = await PreservedGenerationAuthenticationAuditVerifier()
          .verify(auditFile);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _auditIntegrityReports[marker.markerPath] = report;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            report.isValid
                ? 'Audit log integrity verified: ${report.chainedRecordCount} chained records.'
                : 'Audit log integrity check failed: ${report.problem}',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Audit log verification failed: $error';
      });
    }
  }

  Future<void> _cleanupVerifiedRollback(RecoveryMarkerItem marker) async {
    if (_loading ||
        marker.status != RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup ||
        marker.profileId.value == 'unknown') {
      return;
    }

    final password = await _requestMasterPassword();
    if (password == null || !mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    List<int>? databaseKey;
    List<int>? receiptKey;
    var sessionClosedForCleanup = false;
    ProfileAccessScope? cleanupScope;
    try {
      final scope = ProfileAccessScope.of(context);
      cleanupScope = scope;
      if (!await scope.credentials.verify(password)) {
        throw StateError('Master password verification failed.');
      }

      final stagingRoot = await getTemporaryDirectory();
      final documents = await getApplicationDocumentsDirectory();

      // Refresh the marker immediately before using the reviewed item.
      final currentMarkers = await RestoreRecoveryMarkerReconciler().inspect(
        stagingRoot: stagingRoot,
        documentsDirectory: documents,
      );
      final matches = currentMarkers
          .where(
            (candidate) => candidate.markerPath == marker.markerPath,
          )
          .toList();
      if (matches.length != 1 ||
          matches.single.status !=
              RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup ||
          matches.single.profileId != marker.profileId) {
        throw StateError(
            'Recovery marker changed since review. Rescan before cleanup.');
      }

      databaseKey =
          List<int>.from(await scope.databaseKeyEnvelopes.unwrapDatabaseKey(
        profileId: marker.profileId,
        verifiedMasterPassword: password,
      ));
      receiptKey = List<int>.from(
        await EncryptedAttachmentService(profileId: marker.profileId)
            .readStoredKeyForRestore(),
      );

      final liveDatabasePath = await scope.databaseFactory
          .databaseFilePathForRecovery(marker.profileId);
      final liveReceiptPath = Directory(
        '${documents.path}/private_receipts/${marker.profileId.value}',
      ).path;

      // Authenticate the current live generation before asking for destructive
      // cleanup confirmation. This is a fresh check, not trust in marker text.
      final liveReport =
          await RestoreRollbackCryptoAuthenticator().authenticate(
        expectedProfileId: marker.profileId,
        rollbackDatabasePath: liveDatabasePath,
        rollbackReceiptDirectoryPath: liveReceiptPath,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
      );
      if (!liveReport.fullyAuthenticated ||
          liveReport.attachmentCount != marker.verifiedAttachmentCount ||
          liveReport.tableCounts.length != marker.verifiedTableCounts.length ||
          marker.verifiedTableCounts.entries.any(
            (entry) => liveReport.tableCounts[entry.key] != entry.value,
          )) {
        throw StateError(
            'Live profile does not match the verified recovery marker.');
      }

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Delete superseded recovery files?'),
          content: Text(
            'The restored live profile has passed fresh database and receipt authentication.\n\n'
            'This permanently removes the previous-generation rollback database, previous receipt directory, and original restore journal for profile ${marker.profileId.value}.\n\n'
            'The preserved pre-rollback/current-generation copies will NOT be deleted by this action. Continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete superseded files'),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      if (!mounted) return;

      // Do not let the app keep a live database handle while cleanup verifies
      // and deletes the old generation. The profile is reopened afterwards.
      await scope.databaseSession.closeAll();
      sessionClosedForCleanup = true;
      if (scope.databaseSession.openProfileIds.isNotEmpty ||
          scope.databaseFactory.openHandlesCount != 0) {
        throw StateError(
            'A database handle remains open. Cleanup was stopped.');
      }

      final lockDirectory = Directory(
        '${documents.path}/private_restore_maintenance_locks',
      );
      final result = await ProfileMaintenanceCoordinator(
        lockDirectory: lockDirectory,
        cleanupExecutor: VerifiedRestoreCleanupExecutor(
          authenticator: RestoreRollbackCryptoAuthenticator(),
        ),
      ).cleanupVerifiedRollback(
        markerItem: matches.single,
        stagingRoot: stagingRoot,
        documentsDirectory: documents,
        liveDatabasePath: liveDatabasePath,
        databaseKey: databaseKey,
        receiptKey: receiptKey,
        userExplicitlyConfirmed: true,
      );

      await scope.databaseSession.openProfile(
        profileId: marker.profileId,
        masterPassword: password,
      );
      sessionClosedForCleanup = false;

      if (!result.deletedPreviousDatabase ||
          !result.deletedPreviousReceipts ||
          !result.deletedOriginalJournal) {
        throw StateError(
            'Cleanup did not confirm deletion of every superseded artifact.');
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Verified recovery cleanup completed for ${marker.profileId.value}. Preserved current-generation copies remain available.'),
        ),
      );
      await _scan();
    } catch (error) {
      String? reopenError;
      if (sessionClosedForCleanup && cleanupScope != null) {
        try {
          await cleanupScope.databaseSession.openProfile(
            profileId: marker.profileId,
            masterPassword: password,
          );
        } catch (openError) {
          reopenError = '$openError';
        }
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = reopenError == null
            ? 'Recovery cleanup did not complete: $error. Preserve all remaining recovery files and review the marker before retrying.'
            : 'Recovery cleanup did not complete: $error. The profile also could not be reopened: $reopenError. Preserve all recovery files and reopen the profile manually after review.';
      });
    } finally {
      databaseKey?.fillRange(0, databaseKey.length, 0);
      receiptKey?.fillRange(0, receiptKey.length, 0);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scan();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Restore recovery review'),
        actions: [
          IconButton(
            tooltip: 'Rescan recovery files',
            onPressed: _loading ? null : _scan,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.health_and_safety_outlined, size: 48),
          const SizedBox(height: 12),
          Text(
            'Review interrupted restore',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(
            'Review interrupted restore journals and verified recovery markers. Eligible previous-generation data can be restored after authentication. Superseded rollback files can be cleaned only after the live restored profile is authenticated again.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Card(
            color: theme.colorScheme.tertiaryContainer,
            child: const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Do not delete recovery files manually. A journal by itself cannot prove that the database and receipt directory belong to the same generation.',
              ),
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_error != null)
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(_error!),
              ),
            ),
          if (!_loading &&
              _error == null &&
              _reviews.isEmpty &&
              _databaseArtifacts.isEmpty &&
              _markers.isEmpty &&
              _compensationJournalReviews.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'No pending restore journals were found. A new backup restore can proceed through its normal verification steps.'),
              ),
            ),
          if (_databaseArtifacts.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Database restore files requiring manual review',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'These stage/rollback files were found in the SQLCipher database directory. They are not automatically restored or deleted. The affected profiles remain blocked from opening until the files are safely reviewed.',
            ),
            for (final artifact in _databaseArtifacts)
              _DatabaseArtifactLayoutCard(
                artifact: artifact,
                layout: _databaseArtifactLayouts.firstWhere(
                  (snapshot) => snapshot.profileId == artifact.profileId,
                ),
              ),
          ],
          for (final review in _reviews) ...[
            const SizedBox(height: 12),
            _RecoveryItemCard(
              review: review,
              loading: _loading,
              hasDatabaseArtifacts: _databaseArtifacts.any(
                (artifact) => artifact.profileId == review.item.profileId,
              ),
              onRecoverPrevious: () => _recoverPreviousGeneration(review),
            ),
          ],
          if (_compensationJournalReviews.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Compensation transaction journals',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'These journals are discovered read-only. Every entry requires manual review after interruption. The app does not retry operations, install generations, unlock profiles or delete artifacts automatically.',
            ),
            for (final journal in _compensationJournalReviews) ...[
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        journal.fileName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text('Profile: ${journal.profileId}'),
                      Text('Journal snapshots: ${journal.snapshotCount}'),
                      Text('Latest phase: ${journal.phase}'),
                      Text(
                          'In-flight operation: ${journal.inFlightOperation ?? 'None recorded'}'),
                      if (journal.manualReviewRequired)
                        const Text(
                          'MANUAL REVIEW REQUIRED. This listing is not recovery approval.',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
          if (_markers.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Recovery markers and cleanup',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'A verified rollback marker is not itself permission to delete files. Cleanup is offered only after fresh authentication of the live restored generation.',
            ),
          ],
          for (final marker in _markers) ...[
            const SizedBox(height: 12),
            _RecoveryMarkerCard(
              marker: marker,
              loading: _loading,
              onCleanup: () => _cleanupVerifiedRollback(marker),
              preservedReport: _preservedReports[marker.markerPath],
              onAuthenticatePreserved: () =>
                  _authenticatePreservedGeneration(marker),
              auditIntegrityReport: _auditIntegrityReports[marker.markerPath],
              onVerifyAuditLog: () => _verifyPreservedAuditLog(marker),
              rollbackReadiness: _rollbackReadinessReports[marker.markerPath],
              onVerifyRollbackReadiness: () => _verifyRollbackReadiness(marker),
              compensationComparison:
                  _compensationComparisons[marker.markerPath],
              onReviewCompensation: () => _reviewCompensationGeneration(marker),
              journalPreparation: _journalPreparationReports[marker.markerPath],
              preflightReport: _preflightReports[marker.markerPath],
              preservedLiveGeneration: _preservationReports[marker.markerPath],
              preservedReadiness: _preservedReadinessReports[marker.markerPath],
              selectedStaging: _selectedStagingReports[marker.markerPath],
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _loading ? null : _scan,
            icon: const Icon(Icons.refresh),
            label: const Text('Rescan recovery files'),
          ),
        ],
      ),
    );
  }
}

class _CompensationJournalReview {
  const _CompensationJournalReview({
    required this.fileName,
    required this.profileId,
    required this.snapshotCount,
    required this.phase,
    required this.inFlightOperation,
    required this.manualReviewRequired,
  });

  final String fileName;
  final String profileId;
  final int snapshotCount;
  final String phase;
  final String? inFlightOperation;
  final bool manualReviewRequired;
}

class _RecoveryReview {
  const _RecoveryReview({
    required this.item,
    required this.keepCurrent,
    required this.restorePrevious,
  });

  final RestoreRecoveryItem item;
  final RestoreRecoveryDecision keepCurrent;
  final RestoreRecoveryDecision restorePrevious;
}

class _RecoveryMarkerCard extends StatelessWidget {
  const _RecoveryMarkerCard({
    required this.marker,
    required this.loading,
    required this.onCleanup,
    required this.preservedReport,
    required this.onAuthenticatePreserved,
    required this.auditIntegrityReport,
    required this.onVerifyAuditLog,
    required this.rollbackReadiness,
    required this.onVerifyRollbackReadiness,
    required this.compensationComparison,
    required this.onReviewCompensation,
    required this.journalPreparation,
    required this.preflightReport,
    required this.preservedLiveGeneration,
    required this.preservedReadiness,
    required this.selectedStaging,
  });

  final RecoveryMarkerItem marker;
  final bool loading;
  final VoidCallback onCleanup;
  final RestoreRollbackAuthenticationReport? preservedReport;
  final VoidCallback onAuthenticatePreserved;
  final PreservedGenerationAuditIntegrityReport? auditIntegrityReport;
  final VoidCallback onVerifyAuditLog;
  final RollbackReadinessEvidence? rollbackReadiness;
  final VoidCallback onVerifyRollbackReadiness;
  final RestoreCompensationGenerationComparison? compensationComparison;
  final VoidCallback onReviewCompensation;
  final NativeJournalPreparationReport? journalPreparation;
  final RestoreCompensationTransactionPreflightReport? preflightReport;
  final PreservedLiveGenerationArtifacts? preservedLiveGeneration;
  final PreservedRecoveryReadinessReport? preservedReadiness;
  final SelectedGenerationStagingOrchestrationReport? selectedStaging;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canCleanup =
        marker.status == RecoveryMarkerStatus.verifiedRollbackAwaitingCleanup;
    final completed = marker.status == RecoveryMarkerStatus.cleanupCompleted;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  completed
                      ? Icons.verified
                      : (canCleanup
                          ? Icons.cleaning_services
                          : Icons.warning_amber_rounded),
                  color: completed
                      ? theme.colorScheme.primary
                      : (canCleanup
                          ? theme.colorScheme.tertiary
                          : theme.colorScheme.error),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Profile: ${marker.profileId.value}',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Marker status: ${marker.status.name}'),
            Text(
                'Authenticated receipts recorded: ${marker.verifiedAttachmentCount ?? 'Unknown'}'),
            if (marker.cleanupCompletedAtUtc != null) ...[
              const SizedBox(height: 6),
              Text(
                'Cleanup completed (UTC): ${marker.cleanupCompletedAtUtc!.toIso8601String()}',
              ),
              Text(
                'Elapsed since cleanup: ${_elapsedSince(marker.cleanupCompletedAtUtc!, DateTime.now().toUtc())}',
              ),
            ],
            if (marker.status == RecoveryMarkerStatus.cleanupCompleted) ...[
              const SizedBox(height: 6),
              Text(
                'Preserved database: ${marker.preservedCurrentDatabasePath == null ? 'Not recorded' : 'Recorded'}',
              ),
              Text(
                'Preserved receipts: ${marker.preservedCurrentReceiptsPath == null ? 'Not recorded' : 'Recorded'}',
              ),
            ],
            const SizedBox(height: 8),
            Text(marker.explanation),
            if (marker.status ==
                RecoveryMarkerStatus.compensationNeedsManualReview) ...[
              const Divider(height: 24),
              Text(
                'Compensation generation review',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: loading ? null : onReviewCompensation,
                  icon: const Icon(Icons.compare_arrows),
                  label: const Text('Authenticate and compare generations'),
                ),
              ),
              if (compensationComparison != null) ...[
                const SizedBox(height: 8),
                Text(compensationComparison!.summary),
                Text(
                    'Authenticated choices: ${compensationComparison!.authenticatedChoices.map((choice) => choice.name).join(', ')}'),
                const Text(
                  'Count differences are informational only. No generation is selected automatically.',
                ),
              ],
              if (journalPreparation != null) ...[
                const SizedBox(height: 8),
                Text(
                    'Prepared journal: ${journalPreparation!.transactionFileName}'),
                Text(
                    'Read-back snapshots: ${journalPreparation!.snapshotCount}'),
                Text(
                  journalPreparation!.verified
                      ? 'Fresh authorization and native journal read-back passed. Only current-generation staging preservation is enabled; selected-generation installation remains disabled.'
                      : 'Journal preparation could not be verified.',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
              if (preflightReport != null) ...[
                const SizedBox(height: 8),
                const Divider(),
                const Text(
                  'Artifact preservation preflight',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                    'Live database SHA-256: ${preflightReport!.liveFingerprint.databaseSha256}'),
                Text(
                    'Live receipts: ${preflightReport!.liveFingerprint.receiptFileCount} files / ${preflightReport!.liveFingerprint.receiptTotalBytes} bytes'),
                Text(
                    'Preserved database SHA-256: ${preflightReport!.preservedFingerprint.databaseSha256}'),
                Text(
                    'Preserved receipts: ${preflightReport!.preservedFingerprint.receiptFileCount} files / ${preflightReport!.preservedFingerprint.receiptTotalBytes} bytes'),
                Text(
                  preflightReport!.summary,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  preservedLiveGeneration == null
                      ? 'Preflight is read-only. No preservation, installation, rollback, unlock, or cleanup operation was run.'
                      : 'Preflight was read-only. The separately confirmed live-generation copy is shown below; installation, rollback, unlock and cleanup remain disabled.',
                ),
              ],
            ],
            if (preservedReadiness != null) ...[
              const Divider(height: 24),
              const Text(
                'Preserved-generation readiness reconciliation',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              Text('Status: ${preservedReadiness!.status.name}'),
              Text('Journal snapshots: ${preservedReadiness!.journalSnapshotCount}'),
              for (final reason in preservedReadiness!.reasons) Text(reason),
            ],
            if (selectedStaging != null) ...[
              const Divider(height: 24),
              const Text(
                'Selected-generation staging evidence',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              Text('Selected choice: ${selectedStaging!.explicitChoice.name}'),
              Text('Archive SHA-256: ${selectedStaging!.archiveBuild.archiveSha256}'),
              Text('Staged database SHA-256: ${selectedStaging!.stagedDatabase.sha256}'),
              Text('Staged archive SHA-256: ${selectedStaging!.stagedReceiptArchive.sha256}'),
              Text('Evidence binding SHA-256: ${selectedStaging!.evidenceBinding.bindingDigest}'),
              const Text(
                'Staging and evidence binding verified. Archive extraction, installation journal authorization, canonical replacement, rollback, unlock and cleanup remain disabled.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
            if (preservedLiveGeneration != null) ...[
              const Divider(height: 24),
              Text(
                'Live generation preservation',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                  'Preserved database: ${preservedLiveGeneration!.databasePath}'),
              Text(
                  'Database bytes: ${preservedLiveGeneration!.databaseLength}'),
              Text(
                  'Database SHA-256: ${preservedLiveGeneration!.databaseSha256}'),
              Text(
                  'Preserved receipt bundle: ${preservedLiveGeneration!.receiptsBundlePath}'),
              Text(
                  'Receipt bundle bytes: ${preservedLiveGeneration!.receiptsBundleLength}'),
              Text(
                  'Receipt bundle SHA-256: ${preservedLiveGeneration!.receiptsBundleSha256}'),
              Text(
                  'Receipt files: ${preservedLiveGeneration!.receiptFileCount}'),
              const SizedBox(height: 6),
              const Text(
                'Both live-generation resources were copied to app-private staging and verified. Selected-generation installation, rollback execution, profile unlock and artifact cleanup remain disabled.',
              ),
            ],
            const Divider(height: 24),
            Text(
              'Rollback readiness verification',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: loading ? null : onVerifyRollbackReadiness,
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('Verify live database and receipt backup'),
              ),
            ),
            if (rollbackReadiness != null) ...[
              const SizedBox(height: 8),
              Text(
                  'Database authentication: ${rollbackReadiness!.databaseAuthenticated ? 'PASS' : 'FAIL'}'),
              Text(
                  'Receipt authentication: ${rollbackReadiness!.receiptsAuthenticated ? 'PASS' : 'FAIL'}'),
              Text(
                  'Database length: ${rollbackReadiness!.databaseLength} bytes'),
              Text('Database SHA-256: ${rollbackReadiness!.databaseSha256}'),
              Text('Receipt files: ${rollbackReadiness!.receiptCount}'),
              Text(
                  'Receipt manifest SHA-256: ${rollbackReadiness!.receiptManifestSha256}'),
              Text(
                  'Journal durable persistence: ${rollbackReadiness!.journalDurablyPersisted ? 'PASS' : 'NOT VERIFIED'}'),
              Text(
                  'Staging isolation: ${rollbackReadiness!.stagingIsolated ? 'PASS' : 'FAIL'}'),
              const SizedBox(height: 6),
              Text(
                rollbackReadiness!.complete
                    ? 'Rollback readiness checks passed. Fresh candidate authentication and explicit execution approval are still required.'
                    : 'Execution approval is blocked. The transaction journal does not yet have a verified native fsync and directory-fsync guarantee.',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: rollbackReadiness!.complete
                      ? theme.colorScheme.primary
                      : theme.colorScheme.error,
                ),
              ),
            ],
            if (marker.preservedCurrentDatabasePath != null &&
                marker.preservedCurrentReceiptsPath != null) ...[
              const Divider(height: 24),
              Text(
                'Preserved current generation',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              if (preservedReport == null)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: loading ? null : onAuthenticatePreserved,
                    icon: const Icon(Icons.verified_user_outlined),
                    label: const Text('Authenticate preserved generation'),
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cryptographic authentication passed during this screen session.',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                        'SQLCipher integrity: ${preservedReport!.databaseIntegrityPassed ? 'PASS' : 'FAIL'}'),
                    Text(
                        'Foreign-key check: ${preservedReport!.foreignKeyCheckPassed ? 'PASS' : 'FAIL'}'),
                    Text(
                        'Authenticated receipts: ${preservedReport!.authenticatedReceiptCount}/${preservedReport!.attachmentCount}'),
                    Text(
                        'Verified table counts: ${preservedReport!.tableCounts.length}'),
                  ],
                ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: loading ? null : onVerifyAuditLog,
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('Verify audit log integrity'),
                ),
              ),
              if (auditIntegrityReport != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Audit chain: ${auditIntegrityReport!.isValid ? 'VALID' : 'INVALID'}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: auditIntegrityReport!.isValid
                        ? theme.colorScheme.primary
                        : theme.colorScheme.error,
                  ),
                ),
                Text(
                    'Legacy records (not retroactively authenticated): ${auditIntegrityReport!.legacyPrefixRecordCount}'),
                Text(
                    'Hash-linked records: ${auditIntegrityReport!.chainedRecordCount}'),
                if (auditIntegrityReport!.problem != null)
                  Text(auditIntegrityReport!.problem!),
              ],
              const SizedBox(height: 6),
              const Text(
                'Authentication is read-only. The preserved generation is retained; this screen does not delete or overwrite it.',
              ),
            ],
            if (canCleanup) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: loading ? null : onCleanup,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: const Text(
                      'Verify live profile and clean old recovery files'),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'This deletes only the superseded previous-generation database, receipt directory and original restore journal. Preserved current-generation copies are retained.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
            if (completed)
              const Text(
                'Cleanup is recorded as completed. Normal profile authentication is still required before using the profile.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            if (!canCleanup && !completed)
              const Text(
                'Automatic cleanup is blocked. Preserve the remaining artifacts for manual review.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
          ],
        ),
      ),
    );
  }
}

class _RecoveryItemCard extends StatelessWidget {
  const _RecoveryItemCard({
    required this.review,
    required this.loading,
    required this.hasDatabaseArtifacts,
    required this.onRecoverPrevious,
  });

  final _RecoveryReview review;
  final bool loading;
  final bool hasDatabaseArtifacts;
  final VoidCallback onRecoverPrevious;

  @override
  Widget build(BuildContext context) {
    final item = review.item;
    final theme = Theme.of(context);
    final invalid = item.status == RestoreRecoveryStatus.journalInvalid;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  invalid ? Icons.warning_amber_rounded : Icons.restore,
                  color: invalid
                      ? theme.colorScheme.error
                      : theme.colorScheme.tertiary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Profile: ${item.profileId.value}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Status: ${item.status.name}'),
            Text('Interrupted phase: ${item.phase ?? 'Unknown'}'),
            const SizedBox(height: 8),
            Text(item.explanation),
            const Divider(height: 24),
            _DecisionSummary(
              title: 'Keep current generation',
              decision: review.keepCurrent,
            ),
            const SizedBox(height: 12),
            _DecisionSummary(
              title: 'Restore previous generation',
              decision: review.restorePrevious,
            ),
            const SizedBox(height: 8),
            if (hasDatabaseArtifacts)
              const Text(
                'Previous-generation restore is disabled because file-level stage/rollback artifacts exist. Preserve them for dedicated recovery review.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            if (review.restorePrevious.canProceed && !hasDatabaseArtifacts)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: loading ? null : onRecoverPrevious,
                  icon: const Icon(Icons.restore),
                  label: const Text(
                      'Authenticate and restore previous generation'),
                ),
              ),
            const Text(
              'Recovery runs only after master-password verification, SQLCipher and receipt authentication, and a separate confirmation. Invalid journals remain blocked.',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _DecisionSummary extends StatelessWidget {
  const _DecisionSummary({
    required this.title,
    required this.decision,
  });

  final String title;
  final RestoreRecoveryDecision decision;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = decision.canProceed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              ready ? 'Preflight ready' : 'Blocked',
              style: TextStyle(
                color:
                    ready ? theme.colorScheme.primary : theme.colorScheme.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(decision.summary),
      ],
    );
  }
}

String _elapsedSince(DateTime completedUtc, DateTime nowUtc) {
  final elapsed = nowUtc.toUtc().difference(completedUtc.toUtc());
  if (elapsed.isNegative)
    return 'Timestamp is in the future; manual review required';
  final days = elapsed.inDays;
  final hours = elapsed.inHours.remainder(24);
  final minutes = elapsed.inMinutes.remainder(60);
  return '$days days, $hours hours, $minutes minutes';
}


class _DatabaseArtifactLayoutCard extends StatelessWidget {
  const _DatabaseArtifactLayoutCard({
    required this.artifact,
    required this.layout,
  });

  final RestoreDatabaseFileArtifact artifact;
  final RestoreDatabaseArtifactLayoutSnapshot layout;

  @override
  Widget build(BuildContext context) {
    String yesNo(bool value) => value ? 'Present' : 'Not found';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Profile: ${artifact.profileId.value}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text('Structural layout: ${layout.layout.name}'),
            Text('Canonical database: ${yesNo(layout.targetPresent)}'),
            Text('Restore stage: ${yesNo(layout.stagePresent)}'),
            Text('Restore rollback: ${yesNo(layout.rollbackPresent)}'),
            if (layout.stageSidecars.isNotEmpty) ...[
              const SizedBox(height: 6),
              const Text('Stage sidecars'),
              for (final name in layout.stageSidecars) Text(name),
            ],
            if (layout.rollbackSidecars.isNotEmpty) ...[
              const SizedBox(height: 6),
              const Text('Rollback sidecars'),
              for (final name in layout.rollbackSidecars) Text(name),
            ],
            if (layout.unrecognizedNames.isNotEmpty) ...[
              const SizedBox(height: 6),
              const Text('Unrecognized restore-shaped entries'),
              for (final name in layout.unrecognizedNames) Text(name),
            ],
            if (layout.nonRegularNames.isNotEmpty) ...[
              const SizedBox(height: 6),
              const Text('Non-regular or linked entries'),
              for (final name in layout.nonRegularNames) Text(name),
            ],
            const SizedBox(height: 8),
            const Text(
              'This is a file-layout check only. It does not prove that any database is valid or belongs to this profile.',
            ),
            const SizedBox(height: 6),
            const Text(
              'MANUAL REVIEW REQUIRED. Do not delete, rename or replace these files.',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
