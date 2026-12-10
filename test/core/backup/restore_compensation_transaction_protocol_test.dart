import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_fresh_reauthentication_gate.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_authenticator.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_decision_planner.dart';
import 'package:my_money_manager/core/backup/restore_compensation_transaction_protocol.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

class _MemoryJournalStore implements CompensationTransactionJournalStore {
  CompensationTransactionJournal? current;
  final List<String> events = [];

  @override
  Future<void> createExclusive(CompensationTransactionJournal journal) async {
    if (current != null) throw StateError('already exists');
    current = journal;
    events.add('create');
  }

  @override
  Future<void> saveDurably(CompensationTransactionJournal journal) async {
    current = journal;
    events.add('save:${journal.inFlightOperation?.name ?? journal.phase.name}');
  }
}

void main() {
  const profile = ProfileId('profile-1');
  const digest =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

  CompensationGenerationAuthentication report() =>
      const CompensationGenerationAuthentication(
        kind: CompensationGenerationKind.liveGeneration,
        status: CompensationGenerationStatus.authenticated,
        profileId: profile,
        markerDigest: digest,
        databasePath: '/live.db',
        receiptDirectoryPath: '/receipts',
        attachmentCount: 0,
        authenticatedReceiptCount: 0,
        tableCounts: {},
        summary: 'authenticated',
      );

  FreshRecoveryAuthorization authorization() => FreshRecoveryAuthorization(
        status: FreshRecoveryAuthorizationStatus.authorizedForReviewOnly,
        profileId: profile,
        markerPath: '/staging/marker.json',
        markerDigest: digest,
        choice: CompensationRecoveryGenerationChoice.liveGeneration,
        selectedGeneration: report(),
        summary: 'fresh',
      );

  test('prepare requires fresh, profile-bound authenticated choice', () {
    final journal =
        RestoreCompensationTransactionProtocol().prepare(authorization());
    expect(journal.phase, CompensationTransactionPhase.prepared);
    expect(journal.completedOperations, isEmpty);
    expect(journal.permitsProfileUnlock, isFalse);
    expect(journal.permitsArtifactCleanup, isFalse);
    expect(CompensationTransactionJournal.decode(journal.encode()).markerDigest,
        digest);
  });

  test('initial journal is persisted exclusively before any operation',
      () async {
    final store = _MemoryJournalStore();
    final journal =
        await RestoreCompensationTransactionProtocol().createAndPersist(
      authorization: authorization(),
      store: store,
    );
    expect(store.events, ['create']);
    expect(store.current!.phase, CompensationTransactionPhase.prepared);
    expect(journal.phase, CompensationTransactionPhase.prepared);
  });

  test('write-ahead intent is persisted before operation callback', () async {
    final journal =
        RestoreCompensationTransactionProtocol().prepare(authorization());
    final store = _MemoryJournalStore();
    await store.createExclusive(journal);
    final events = <String>[];
    final completed =
        await RestoreCompensationTransactionStepRunner().executeNext(
      journal: journal,
      operation: CompensationTransactionOperation.preserveLiveDatabase,
      store: store,
      performOperation: (operation) async {
        events.add('operation');
        expect(store.current!.inFlightOperation, operation);
      },
    );
    expect(store.events,
        ['create', 'save:preserveLiveDatabase', 'save:liveDatabasePreserved']);
    expect(events, ['operation']);
    expect(completed.phase, CompensationTransactionPhase.liveDatabasePreserved);
  });

  test('out-of-order operation is rejected', () {
    final journal =
        RestoreCompensationTransactionProtocol().prepare(authorization());
    expect(
      () => journal
          .begin(CompensationTransactionOperation.installSelectedDatabase),
      throwsStateError,
    );
  });

  test('crash-like operation failure leaves write-ahead intent in journal',
      () async {
    final journal =
        RestoreCompensationTransactionProtocol().prepare(authorization());
    final store = _MemoryJournalStore();
    await store.createExclusive(journal);
    await expectLater(
      RestoreCompensationTransactionStepRunner().executeNext(
        journal: journal,
        operation: CompensationTransactionOperation.preserveLiveDatabase,
        store: store,
        performOperation: (_) async =>
            throw StateError('simulated interruption'),
      ),
      throwsStateError,
    );
    expect(store.current!.inFlightOperation,
        CompensationTransactionOperation.preserveLiveDatabase);
    expect(store.current!.phase, CompensationTransactionPhase.prepared);
    expect(
      CompensationTransactionJournal.decode(store.current!.encode())
          .inFlightOperation,
      CompensationTransactionOperation.preserveLiveDatabase,
    );
  });

  test('rollback cannot begin until both live resources are preserved', () {
    final journal =
        RestoreCompensationTransactionProtocol().prepare(authorization());
    final dbPreserved = journal
        .begin(CompensationTransactionOperation.preserveLiveDatabase)
        .completeInFlight();
    expect(
        () => dbPreserved.requestRollback('INSTALL_FAILED'), throwsStateError);
    final receiptsPreserved = dbPreserved
        .begin(CompensationTransactionOperation.preserveLiveReceipts)
        .completeInFlight();
    expect(
      receiptsPreserved.requestRollback('INSTALL_FAILED').phase,
      CompensationTransactionPhase.rollbackRequired,
    );
  });

  test('selected generation cannot complete before verification', () {
    final journal =
        RestoreCompensationTransactionProtocol().prepare(authorization());
    expect(() => journal.completeSelectedGeneration(), throwsStateError);
  });

  test('manual recovery state never permits profile unlock or cleanup', () {
    final journal = RestoreCompensationTransactionProtocol()
        .prepare(authorization())
        .markManualRecoveryRequired('UNCERTAIN_OPERATION');
    expect(journal.phase, CompensationTransactionPhase.manualRecoveryRequired);
    expect(journal.permitsProfileUnlock, isFalse);
    expect(journal.permitsArtifactCleanup, isFalse);
  });

  test('journal history must start with exact prepared snapshot', () {
    final initial =
        RestoreCompensationTransactionProtocol().prepare(authorization());
    final intent = initial.begin(
      CompensationTransactionOperation.preserveLiveDatabase,
    );
    final completed = intent.completeInFlight();

    expect(initial.isValidSuccessor(intent), isTrue);
    expect(intent.isValidSuccessor(completed), isTrue);
    expect(
      initial.isValidSuccessor(completed),
      isFalse,
      reason: 'A skipped write-ahead intent must not be accepted.',
    );
    expect(
      completed.isValidSuccessor(initial),
      isFalse,
      reason: 'A truncated/reordered journal prefix must not be accepted.',
    );
  });

  test('journal history rejects duplicate and changed transitions', () {
    final initial =
        RestoreCompensationTransactionProtocol().prepare(authorization());
    final intent = initial.begin(
      CompensationTransactionOperation.preserveLiveDatabase,
    );
    final duplicateIntent = intent.begin(
      CompensationTransactionOperation.preserveLiveDatabase,
    );

    expect(intent.isValidSuccessor(duplicateIntent), isFalse);
    expect(initial.isValidSuccessor(initial), isFalse);
  });

  test('manual review preserves in-flight operation and is terminal', () {
    final initial =
        RestoreCompensationTransactionProtocol().prepare(authorization());
    final intent = initial.begin(
      CompensationTransactionOperation.preserveLiveDatabase,
    );
    final manual = intent.markManualRecoveryRequired('INTERRUPTED');
    expect(intent.isValidSuccessor(manual), isTrue);
    expect(manual.isValidSuccessor(intent), isFalse);
  });

  test('tampered journal operation history is rejected', () {
    expect(
      () => CompensationTransactionJournal.decode(
        '{"v":1,"profile_id":"profile-1","marker_path":"/staging/marker.json",'
        '"marker_sha256":"$digest","choice":"liveGeneration","phase":"prepared",'
        '"completed_operations":["installSelectedDatabase"],'
        '"in_flight_operation":null,"last_error_code":null}',
      ),
      throwsFormatException,
    );
  });
}
