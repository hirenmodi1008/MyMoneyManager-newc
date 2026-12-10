import 'dart:convert';

import 'package:path/path.dart' as p;

import '../profiles/profile_id.dart';
import 'restore_compensation_fresh_reauthentication_gate.dart';
import 'restore_compensation_generation_decision_planner.dart';

enum CompensationTransactionPhase {
  prepared,
  liveDatabasePreserved,
  liveReceiptsPreserved,
  selectedReceiptsInstalled,
  selectedDatabaseInstalled,
  selectedGenerationVerified,
  rollbackRequired,
  rollbackLiveReceiptsRestored,
  rollbackLiveDatabaseRestored,
  rollbackVerified,
  completed,
  manualRecoveryRequired,
}

enum CompensationTransactionOperation {
  preserveLiveDatabase,
  preserveLiveReceipts,
  installSelectedReceipts,
  installSelectedDatabase,
  verifySelectedGeneration,
  restoreLiveReceipts,
  restoreLiveDatabase,
  verifyRestoredLiveGeneration,
}

class CompensationTransactionJournal {
  const CompensationTransactionJournal._({
    required this.version,
    required this.profileId,
    required this.markerPath,
    required this.markerDigest,
    required this.choice,
    required this.phase,
    required this.completedOperations,
    required this.inFlightOperation,
    required this.lastErrorCode,
  });

  final int version;
  final ProfileId profileId;
  final String markerPath;
  final String markerDigest;
  final CompensationRecoveryGenerationChoice choice;
  final CompensationTransactionPhase phase;
  final List<CompensationTransactionOperation> completedOperations;
  final CompensationTransactionOperation? inFlightOperation;
  final String? lastErrorCode;

  bool get terminal =>
      phase == CompensationTransactionPhase.completed ||
      phase == CompensationTransactionPhase.manualRecoveryRequired;

  bool get permitsProfileUnlock =>
      phase == CompensationTransactionPhase.completed;

  bool get permitsArtifactCleanup => false;

  CompensationTransactionJournal begin(
    CompensationTransactionOperation operation,
  ) {
    if (terminal || inFlightOperation != null) {
      throw StateError('A terminal transaction journal cannot be advanced.');
    }
    final expected = _nextOperation(phase);
    if (expected != operation) {
      throw StateError(
        'Out-of-order transaction operation. Expected $expected, received $operation.',
      );
    }
    return _copy(inFlightOperation: operation);
  }

  CompensationTransactionJournal completeInFlight() {
    final operation = inFlightOperation;
    if (operation == null || terminal) {
      throw StateError('There is no in-flight operation to complete.');
    }
    final nextPhase = switch (operation) {
      CompensationTransactionOperation.preserveLiveDatabase =>
        CompensationTransactionPhase.liveDatabasePreserved,
      CompensationTransactionOperation.preserveLiveReceipts =>
        CompensationTransactionPhase.liveReceiptsPreserved,
      CompensationTransactionOperation.installSelectedReceipts =>
        CompensationTransactionPhase.selectedReceiptsInstalled,
      CompensationTransactionOperation.installSelectedDatabase =>
        CompensationTransactionPhase.selectedDatabaseInstalled,
      CompensationTransactionOperation.verifySelectedGeneration =>
        CompensationTransactionPhase.selectedGenerationVerified,
      CompensationTransactionOperation.restoreLiveReceipts =>
        CompensationTransactionPhase.rollbackLiveReceiptsRestored,
      CompensationTransactionOperation.restoreLiveDatabase =>
        CompensationTransactionPhase.rollbackLiveDatabaseRestored,
      CompensationTransactionOperation.verifyRestoredLiveGeneration =>
        CompensationTransactionPhase.rollbackVerified,
    };
    return CompensationTransactionJournal._(
      version: version,
      profileId: profileId,
      markerPath: markerPath,
      markerDigest: markerDigest,
      choice: choice,
      phase: nextPhase,
      completedOperations:
          List.unmodifiable([...completedOperations, operation]),
      inFlightOperation: null,
      lastErrorCode: lastErrorCode,
    );
  }

  CompensationTransactionJournal requestRollback(String safeErrorCode) {
    if (terminal ||
        inFlightOperation != null ||
        !{
          CompensationTransactionPhase.liveReceiptsPreserved,
          CompensationTransactionPhase.selectedReceiptsInstalled,
          CompensationTransactionPhase.selectedDatabaseInstalled,
        }.contains(phase)) {
      throw StateError('Rollback cannot start from this transaction phase.');
    }
    if (!RegExp(r'^[A-Z0-9_]{1,64}$').hasMatch(safeErrorCode)) {
      throw ArgumentError('A bounded machine-safe error code is required.');
    }
    return CompensationTransactionJournal._(
      version: version,
      profileId: profileId,
      markerPath: markerPath,
      markerDigest: markerDigest,
      choice: choice,
      phase: CompensationTransactionPhase.rollbackRequired,
      completedOperations: completedOperations,
      inFlightOperation: null,
      lastErrorCode: safeErrorCode,
    );
  }

  CompensationTransactionJournal markManualRecoveryRequired(
    String safeErrorCode,
  ) {
    if (terminal || !RegExp(r'^[A-Z0-9_]{1,64}$').hasMatch(safeErrorCode)) {
      throw StateError('Manual-recovery transition is invalid.');
    }
    return CompensationTransactionJournal._(
      version: version,
      profileId: profileId,
      markerPath: markerPath,
      markerDigest: markerDigest,
      choice: choice,
      phase: CompensationTransactionPhase.manualRecoveryRequired,
      completedOperations: completedOperations,
      inFlightOperation: inFlightOperation,
      lastErrorCode: safeErrorCode,
    );
  }

  CompensationTransactionJournal completeRollback() {
    if (phase != CompensationTransactionPhase.rollbackVerified) {
      throw StateError(
          'Rollback cannot complete before restored-live verification.');
    }
    return CompensationTransactionJournal._(
      version: version,
      profileId: profileId,
      markerPath: markerPath,
      markerDigest: markerDigest,
      choice: choice,
      phase: CompensationTransactionPhase.completed,
      completedOperations: completedOperations,
      inFlightOperation: null,
      lastErrorCode: lastErrorCode,
    );
  }

  CompensationTransactionJournal completeSelectedGeneration() {
    if (phase != CompensationTransactionPhase.selectedGenerationVerified) {
      throw StateError(
          'Recovery cannot complete before selected-generation verification.');
    }
    return CompensationTransactionJournal._(
      version: version,
      profileId: profileId,
      markerPath: markerPath,
      markerDigest: markerDigest,
      choice: choice,
      phase: CompensationTransactionPhase.completed,
      completedOperations: completedOperations,
      inFlightOperation: null,
      lastErrorCode: null,
    );
  }

  CompensationTransactionJournal _copy({
    CompensationTransactionPhase? phase,
    CompensationTransactionOperation? inFlightOperation,
    String? lastErrorCode,
  }) =>
      CompensationTransactionJournal._(
        version: version,
        profileId: profileId,
        markerPath: markerPath,
        markerDigest: markerDigest,
        choice: choice,
        phase: phase ?? this.phase,
        completedOperations: completedOperations,
        inFlightOperation: inFlightOperation,
        lastErrorCode: lastErrorCode ?? this.lastErrorCode,
      );

  Map<String, Object?> toJson() => {
        'v': version,
        'profile_id': profileId.value,
        'marker_path': markerPath,
        'marker_sha256': markerDigest,
        'choice': choice.name,
        'phase': phase.name,
        'completed_operations':
            completedOperations.map((operation) => operation.name).toList(),
        'in_flight_operation': inFlightOperation?.name,
        'last_error_code': lastErrorCode,
      };

  String encode() => jsonEncode(toJson());

  static CompensationTransactionJournal decode(String encoded) {
    if (encoded.length > 16 * 1024) {
      throw const FormatException('Transaction journal exceeds 16 KiB.');
    }
    final decoded = jsonDecode(encoded);
    if (decoded is! Map<String, dynamic> ||
        decoded.length != 9 ||
        decoded['v'] != 1 ||
        decoded['profile_id'] is! String ||
        decoded['marker_path'] is! String ||
        decoded['marker_sha256'] is! String ||
        decoded['choice'] is! String ||
        decoded['phase'] is! String ||
        decoded['completed_operations'] is! List ||
        !(decoded['in_flight_operation'] == null ||
            decoded['in_flight_operation'] is String) ||
        !(decoded['last_error_code'] == null ||
            decoded['last_error_code'] is String)) {
      throw const FormatException('Transaction journal shape is invalid.');
    }
    final profile = decoded['profile_id'] as String;
    final marker = decoded['marker_path'] as String;
    final digest = decoded['marker_sha256'] as String;
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(profile) ||
        marker.trim().isEmpty ||
        !p.isAbsolute(marker) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
      throw const FormatException('Transaction journal identity is invalid.');
    }
    T enumValue<T extends Enum>(List<T> values, String value) =>
        values.firstWhere((item) => item.name == value,
            orElse: () =>
                throw const FormatException('Unknown journal enum value.'));
    final operations = (decoded['completed_operations'] as List).map((item) {
      if (item is! String)
        throw const FormatException('Invalid operation entry.');
      return enumValue(CompensationTransactionOperation.values, item);
    }).toList();
    final journal = CompensationTransactionJournal._(
      version: 1,
      profileId: ProfileId(profile),
      markerPath: marker,
      markerDigest: digest,
      choice: enumValue(
        CompensationRecoveryGenerationChoice.values,
        decoded['choice'] as String,
      ),
      phase: enumValue(
        CompensationTransactionPhase.values,
        decoded['phase'] as String,
      ),
      completedOperations: List.unmodifiable(operations),
      inFlightOperation: decoded['in_flight_operation'] == null
          ? null
          : enumValue(
              CompensationTransactionOperation.values,
              decoded['in_flight_operation'] as String,
            ),
      lastErrorCode: decoded['last_error_code'] as String?,
    );
    journal._validateHistory();
    return journal;
  }

  /// Returns whether [next] is one legal durable append after this snapshot.
  /// Journal readers use this to reject missing, duplicated, or reordered records.
  bool isValidSuccessor(CompensationTransactionJournal next) {
    if (profileId != next.profileId ||
        markerPath != next.markerPath ||
        markerDigest != next.markerDigest ||
        choice != next.choice ||
        terminal) {
      return false;
    }
    final sameCompleted = completedOperations.length ==
            next.completedOperations.length &&
        completedOperations.asMap().entries.every(
          (entry) => next.completedOperations[entry.key] == entry.value,
        );
    final appendedCompleted = next.completedOperations.length ==
            completedOperations.length + 1 &&
        completedOperations.asMap().entries.every(
          (entry) => next.completedOperations[entry.key] == entry.value,
        );

    // Persisting the write-ahead intent.
    if (inFlightOperation == null &&
        next.inFlightOperation != null &&
        sameCompleted &&
        next.phase == phase &&
        next.inFlightOperation == _nextOperation(phase) &&
        next.lastErrorCode == lastErrorCode) {
      return true;
    }

    // Persisting completion of the exact previously recorded intent.
    if (inFlightOperation != null &&
        next.inFlightOperation == null &&
        appendedCompleted &&
        next.completedOperations.last == inFlightOperation &&
        next.phase == _phaseAfter(inFlightOperation!) &&
        next.lastErrorCode == lastErrorCode) {
      return true;
    }

    // A rollback request is a journal-only transition after both live
    // resources have been preserved, before any rollback operation begins.
    if (inFlightOperation == null &&
        next.inFlightOperation == null &&
        sameCompleted &&
        next.phase == CompensationTransactionPhase.rollbackRequired &&
        {
          CompensationTransactionPhase.liveReceiptsPreserved,
          CompensationTransactionPhase.selectedReceiptsInstalled,
          CompensationTransactionPhase.selectedDatabaseInstalled,
        }.contains(phase) &&
        next.lastErrorCode != null) {
      return true;
    }

    // Manual review preserves the exact in-flight state and operation history.
    if (next.phase == CompensationTransactionPhase.manualRecoveryRequired &&
        next.inFlightOperation == inFlightOperation &&
        sameCompleted &&
        next.lastErrorCode != null) {
      return true;
    }

    // Completion is a terminal journal record after a verified generation.
    return inFlightOperation == null &&
        next.inFlightOperation == null &&
        sameCompleted &&
        next.phase == CompensationTransactionPhase.completed &&
        next.lastErrorCode == lastErrorCode &&
        (phase == CompensationTransactionPhase.selectedGenerationVerified ||
            phase == CompensationTransactionPhase.rollbackVerified);
  }

  static CompensationTransactionPhase _phaseAfterCompleted(
    List<CompensationTransactionOperation> completed,
  ) {
    if (completed.isEmpty) return CompensationTransactionPhase.prepared;
    return _phaseAfter(completed.last);
  }

  static CompensationTransactionPhase _phaseAfter(
    CompensationTransactionOperation operation,
  ) =>
      switch (operation) {
        CompensationTransactionOperation.preserveLiveDatabase =>
          CompensationTransactionPhase.liveDatabasePreserved,
        CompensationTransactionOperation.preserveLiveReceipts =>
          CompensationTransactionPhase.liveReceiptsPreserved,
        CompensationTransactionOperation.installSelectedReceipts =>
          CompensationTransactionPhase.selectedReceiptsInstalled,
        CompensationTransactionOperation.installSelectedDatabase =>
          CompensationTransactionPhase.selectedDatabaseInstalled,
        CompensationTransactionOperation.verifySelectedGeneration =>
          CompensationTransactionPhase.selectedGenerationVerified,
        CompensationTransactionOperation.restoreLiveReceipts =>
          CompensationTransactionPhase.rollbackLiveReceiptsRestored,
        CompensationTransactionOperation.restoreLiveDatabase =>
          CompensationTransactionPhase.rollbackLiveDatabaseRestored,
        CompensationTransactionOperation.verifyRestoredLiveGeneration =>
          CompensationTransactionPhase.rollbackVerified,
      };

  void _validateHistory() {
    const forward = [
      CompensationTransactionOperation.preserveLiveDatabase,
      CompensationTransactionOperation.preserveLiveReceipts,
      CompensationTransactionOperation.installSelectedReceipts,
      CompensationTransactionOperation.installSelectedDatabase,
      CompensationTransactionOperation.verifySelectedGeneration,
    ];
    const rollback = [
      CompensationTransactionOperation.restoreLiveReceipts,
      CompensationTransactionOperation.restoreLiveDatabase,
      CompensationTransactionOperation.verifyRestoredLiveGeneration,
    ];
    final forwardCount = completedOperations
        .where((operation) => forward.contains(operation))
        .length;
    if (completedOperations.take(forwardCount).toList().join('|') !=
        forward.take(forwardCount).toList().join('|')) {
      throw const FormatException(
          'Transaction journal operation history is out of order.');
    }
    final rollbackOps = completedOperations.where(rollback.contains).toList();
    if (rollbackOps.length > rollback.length ||
        rollbackOps.join('|') != rollback.take(rollbackOps.length).join('|') ||
        (rollbackOps.isNotEmpty && forwardCount < 2)) {
      throw const FormatException('Transaction rollback history is invalid.');
    }
    if (inFlightOperation != null) {
      final completedPrefixIsForward = rollbackOps.isEmpty;
      final expectedManualOperation = rollbackOps.isNotEmpty ||
              rollback.contains(inFlightOperation)
          ? (forwardCount >= 2 &&
                  forwardCount <= 4 &&
                  rollbackOps.length < rollback.length
              ? rollback[rollbackOps.length]
              : null)
          : (completedPrefixIsForward
              ? _nextOperation(_phaseAfterCompleted(completedOperations))
              : null);
      final expectedOperation =
          phase == CompensationTransactionPhase.manualRecoveryRequired
              ? expectedManualOperation
              : _nextOperation(phase);
      if (completedOperations.contains(inFlightOperation) ||
          expectedOperation != inFlightOperation) {
        throw const FormatException(
          'In-flight operation does not match the exact next operation in journal history.',
        );
      }
    }
    if (lastErrorCode != null &&
        !RegExp(r'^[A-Z0-9_]{1,64}$').hasMatch(lastErrorCode!)) {
      throw const FormatException('Transaction error code is invalid.');
    }
    if ((phase == CompensationTransactionPhase.rollbackRequired ||
            phase == CompensationTransactionPhase.manualRecoveryRequired) &&
        lastErrorCode == null) {
      throw const FormatException(
          'Recovery-required journal has no error code.');
    }
    final errorPermittedPhases = {
      CompensationTransactionPhase.rollbackRequired,
      CompensationTransactionPhase.rollbackLiveReceiptsRestored,
      CompensationTransactionPhase.rollbackLiveDatabaseRestored,
      CompensationTransactionPhase.rollbackVerified,
      CompensationTransactionPhase.manualRecoveryRequired,
      CompensationTransactionPhase.completed,
    };
    if (lastErrorCode != null && !errorPermittedPhases.contains(phase)) {
      throw const FormatException(
        'A non-recovery journal phase cannot carry a recovery error code.',
      );
    }
    if ({
          CompensationTransactionPhase.rollbackLiveReceiptsRestored,
          CompensationTransactionPhase.rollbackLiveDatabaseRestored,
          CompensationTransactionPhase.rollbackVerified,
        }.contains(phase) &&
        lastErrorCode == null) {
      throw const FormatException(
        'Rollback progress journal has no originating error code.',
      );
    }
    if (phase != CompensationTransactionPhase.manualRecoveryRequired &&
        phase != CompensationTransactionPhase.rollbackRequired &&
        phase != CompensationTransactionPhase.completed) {
      final expectedPhase = completedOperations.isEmpty
          ? CompensationTransactionPhase.prepared
          : switch (completedOperations.last) {
              CompensationTransactionOperation.preserveLiveDatabase =>
                CompensationTransactionPhase.liveDatabasePreserved,
              CompensationTransactionOperation.preserveLiveReceipts =>
                CompensationTransactionPhase.liveReceiptsPreserved,
              CompensationTransactionOperation.installSelectedReceipts =>
                CompensationTransactionPhase.selectedReceiptsInstalled,
              CompensationTransactionOperation.installSelectedDatabase =>
                CompensationTransactionPhase.selectedDatabaseInstalled,
              CompensationTransactionOperation.verifySelectedGeneration =>
                CompensationTransactionPhase.selectedGenerationVerified,
              CompensationTransactionOperation.restoreLiveReceipts =>
                CompensationTransactionPhase.rollbackLiveReceiptsRestored,
              CompensationTransactionOperation.restoreLiveDatabase =>
                CompensationTransactionPhase.rollbackLiveDatabaseRestored,
              CompensationTransactionOperation.verifyRestoredLiveGeneration =>
                CompensationTransactionPhase.rollbackVerified,
            };
      if (phase != expectedPhase) {
        throw const FormatException(
            'Transaction phase does not match completed operation history.');
      }
    }
    final hasRollbackIntent = inFlightOperation != null &&
        rollback.contains(inFlightOperation);
    if (phase == CompensationTransactionPhase.manualRecoveryRequired &&
        (rollbackOps.isNotEmpty || hasRollbackIntent) &&
        (forwardCount < 2 ||
            forwardCount > 4 ||
            rollbackOps.length > 3)) {
      throw const FormatException(
        'Manual-review rollback history has an impossible preservation or rollback prefix.',
      );
    }
    if (phase == CompensationTransactionPhase.rollbackRequired &&
        (forwardCount < 2 || forwardCount > 4 || rollbackOps.isNotEmpty)) {
      throw const FormatException(
          'Rollback-required phase lacks preserved live artifacts.');
    }
    final isRollbackPhase = {
      CompensationTransactionPhase.rollbackRequired,
      CompensationTransactionPhase.rollbackLiveReceiptsRestored,
      CompensationTransactionPhase.rollbackLiveDatabaseRestored,
      CompensationTransactionPhase.rollbackVerified,
    }.contains(phase);
    if (rollbackOps.isNotEmpty && !isRollbackPhase &&
        phase != CompensationTransactionPhase.manualRecoveryRequired &&
        phase != CompensationTransactionPhase.completed) {
      throw const FormatException(
        'Rollback operations cannot appear in a selected-generation history.',
      );
    }
    if (isRollbackPhase &&
        (forwardCount < 2 || forwardCount > 4)) {
      throw const FormatException(
        'Rollback history must follow preservation and precede selected-generation verification.',
      );
    }
    if (phase == CompensationTransactionPhase.rollbackLiveReceiptsRestored &&
        rollbackOps.length != 1) {
      throw const FormatException(
          'Rollback receipt phase has invalid operation history.');
    }
    if (phase == CompensationTransactionPhase.rollbackLiveDatabaseRestored &&
        rollbackOps.length != 2) {
      throw const FormatException(
          'Rollback database phase has invalid operation history.');
    }
    if (phase == CompensationTransactionPhase.rollbackVerified &&
        rollbackOps.length != 3) {
      throw const FormatException(
          'Rollback verification phase has invalid operation history.');
    }
    if (phase == CompensationTransactionPhase.completed) {
      final selectedCompleted = completedOperations.isNotEmpty &&
          completedOperations.last ==
              CompensationTransactionOperation.verifySelectedGeneration;
      final rollbackCompleted = completedOperations.isNotEmpty &&
          completedOperations.last ==
              CompensationTransactionOperation.verifyRestoredLiveGeneration;
      if ((!selectedCompleted && !rollbackCompleted) ||
          (selectedCompleted &&
              (rollbackOps.isNotEmpty || lastErrorCode != null)) ||
          (rollbackCompleted &&
              (rollbackOps.length != 3 ||
                  forwardCount < 2 ||
                  forwardCount > 4 ||
                  lastErrorCode == null))) {
        throw const FormatException(
          'Completed journal has inconsistent verification or rollback history.',
        );
      }
    }
  }

  static CompensationTransactionOperation? _nextOperation(
    CompensationTransactionPhase phase,
  ) =>
      switch (phase) {
        CompensationTransactionPhase.prepared =>
          CompensationTransactionOperation.preserveLiveDatabase,
        CompensationTransactionPhase.liveDatabasePreserved =>
          CompensationTransactionOperation.preserveLiveReceipts,
        CompensationTransactionPhase.liveReceiptsPreserved =>
          CompensationTransactionOperation.installSelectedReceipts,
        CompensationTransactionPhase.selectedReceiptsInstalled =>
          CompensationTransactionOperation.installSelectedDatabase,
        CompensationTransactionPhase.selectedDatabaseInstalled =>
          CompensationTransactionOperation.verifySelectedGeneration,
        CompensationTransactionPhase.rollbackRequired =>
          CompensationTransactionOperation.restoreLiveReceipts,
        CompensationTransactionPhase.rollbackLiveReceiptsRestored =>
          CompensationTransactionOperation.restoreLiveDatabase,
        CompensationTransactionPhase.rollbackLiveDatabaseRestored =>
          CompensationTransactionOperation.verifyRestoredLiveGeneration,
        CompensationTransactionPhase.selectedGenerationVerified ||
        CompensationTransactionPhase.rollbackVerified ||
        CompensationTransactionPhase.completed ||
        CompensationTransactionPhase.manualRecoveryRequired =>
          null,
      };
}

/// Implementations must durably persist each snapshot and reject creation if
/// a journal already exists. A platform adapter must verify exclusive-create
/// and same-volume atomic replacement semantics before being enabled.
abstract interface class CompensationTransactionJournalStore {
  Future<void> createExclusive(CompensationTransactionJournal journal);
  Future<void> saveDurably(CompensationTransactionJournal journal);
}

/// Write-ahead single-step runner. The in-flight intent is persisted before
/// the injected filesystem operation. A crash or failed completion write
/// leaves an inspectable in-flight journal and must block automatic resume.
class RestoreCompensationTransactionStepRunner {
  Future<CompensationTransactionJournal> executeNext({
    required CompensationTransactionJournal journal,
    required CompensationTransactionOperation operation,
    required CompensationTransactionJournalStore store,
    required Future<void> Function(CompensationTransactionOperation operation)
        performOperation,
  }) async {
    final intent = journal.begin(operation);
    await store.saveDurably(intent);
    await performOperation(operation);
    final completed = intent.completeInFlight();
    await store.saveDurably(completed);
    return completed;
  }
}

/// Creates a transaction journal only from a fresh, explicit, profile-bound
/// review result. It produces protocol state, not filesystem authorization.
class RestoreCompensationTransactionProtocol {
  CompensationTransactionJournal prepare(
    FreshRecoveryAuthorization authorization,
  ) {
    final selected = authorization.selectedGeneration;
    if (authorization.status !=
            FreshRecoveryAuthorizationStatus.authorizedForReviewOnly ||
        authorization.choice == null ||
        selected == null ||
        !selected.fullyAuthenticated ||
        selected.profileId != authorization.profileId ||
        selected.markerDigest != authorization.markerDigest ||
        authorization.markerPath.trim().isEmpty ||
        authorization.markerDigest.length != 64 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(authorization.markerDigest)) {
      throw StateError(
        'A fresh authenticated explicit choice is required before transaction preparation.',
      );
    }
    return CompensationTransactionJournal._(
      version: 1,
      profileId: authorization.profileId,
      markerPath: authorization.markerPath,
      markerDigest: authorization.markerDigest,
      choice: authorization.choice!,
      phase: CompensationTransactionPhase.prepared,
      completedOperations: const [],
      inFlightOperation: null,
      lastErrorCode: null,
    );
  }

  Future<CompensationTransactionJournal> createAndPersist({
    required FreshRecoveryAuthorization authorization,
    required CompensationTransactionJournalStore store,
  }) async {
    final journal = prepare(authorization);
    await store.createExclusive(journal);
    return journal;
  }
}
