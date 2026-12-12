import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_native_capabilities.dart';
import 'package:my_money_manager/core/backup/restore_compensation_transaction_protocol.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.hirenmodi1008/money_manager/restore_fs');
  const digest =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

  Map<String, Object?> record({
    String phase = 'prepared',
    List<String> completed = const [],
    String? inFlight,
    String? error,
  }) =>
      {
        'v': 1,
        'profile_id': 'profile-1',
        'marker_path': '/staging/marker.json',
        'marker_sha256': digest,
        'choice': 'liveGeneration',
        'phase': phase,
        'completed_operations': completed,
        'in_flight_operation': inFlight,
        'last_error_code': error,
      };

  Future<void> readBytes(List<Map<String, Object?>> records) async {
    final bytes = Uint8List.fromList(utf8.encode(
      records.map(jsonEncode).join('\n') + '\n',
    ));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'readDurableTransactionJournal') return bytes;
      throw PlatformException(code: 'unexpected', message: call.method);
    });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('native durable journal store rejects invalid generated names', () {
    expect(
      () => NativeDurableCompensationTransactionJournalStore(
        transactionFileName: '../escape.txn.jsonl',
      ),
      throwsArgumentError,
    );
    expect(
      () => NativeDurableCompensationTransactionJournalStore(
        transactionFileName: 'x' * 121 + '.txn.jsonl',
      ),
      throwsArgumentError,
    );
  });

  test('native reader accepts exact initial snapshot and legal intent append',
      () async {
    await readBytes([
      record(),
      record(inFlight: 'preserveLiveDatabase'),
    ]);
    final snapshots =
        await NativeDurableCompensationTransactionJournalStore(
      transactionFileName: 'restore.txn.jsonl',
    ).readSnapshots();
    expect(snapshots, hasLength(2));
    expect(snapshots.last.inFlightOperation?.name, 'preserveLiveDatabase');
  });

  test('native reader rejects journal with truncated leading prefix', () async {
    await readBytes([
      record(
        phase: 'liveDatabasePreserved',
        completed: ['preserveLiveDatabase'],
      ),
    ]);
    await expectLater(
      NativeDurableCompensationTransactionJournalStore(
        transactionFileName: 'restore.txn.jsonl',
      ).readSnapshots(),
      throwsFormatException,
    );
  });

  test('native reader rejects duplicate and skipped transition records',
      () async {
    await readBytes([record(), record()]);
    await expectLater(
      NativeDurableCompensationTransactionJournalStore(
        transactionFileName: 'restore.txn.jsonl',
      ).readSnapshots(),
      throwsFormatException,
    );

    await readBytes([
      record(),
      record(
        phase: 'liveDatabasePreserved',
        completed: ['preserveLiveDatabase'],
      ),
    ]);
    await expectLater(
      NativeDurableCompensationTransactionJournalStore(
        transactionFileName: 'restore.txn.jsonl',
      ).readSnapshots(),
      throwsFormatException,
    );
  });

  test('native reader rejects partial final record', () async {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(record())));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => bytes);
    await expectLater(
      NativeDurableCompensationTransactionJournalStore(
        transactionFileName: 'restore.txn.jsonl',
      ).readSnapshots(),
      throwsFormatException,
    );
  });

  test('native journal creation rejects a non-initial first snapshot', () async {
    var nativeCreateCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'createDurableTransactionJournal') {
        nativeCreateCalls++;
        return true;
      }
      throw PlatformException(code: 'unexpected', message: call.method);
    });

    final invalidInitial = CompensationTransactionJournal.decode(
      jsonEncode(record(
        phase: 'liveDatabasePreserved',
        completed: ['preserveLiveDatabase'],
      )),
    );
    await expectLater(
      NativeDurableCompensationTransactionJournalStore(
        transactionFileName: 'restore.txn.jsonl',
      ).createExclusive(invalidInitial),
      throwsStateError,
    );
    expect(nativeCreateCalls, 0);
  });

  test('native journal creation persists exact initial prepared snapshot',
      () async {
    var nativeCreateCalls = 0;
    String? persistedContents;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'createDurableTransactionJournal') {
        nativeCreateCalls++;
        persistedContents = call.arguments['contents'] as String?;
        final created = CompensationTransactionJournal.decode(
          (persistedContents ?? '').trimRight(),
        );
        expect(created.phase, CompensationTransactionPhase.prepared);
        expect(created.completedOperations, isEmpty);
        expect(created.inFlightOperation, isNull);
        expect(created.lastErrorCode, isNull);
        return true;
      }
      throw PlatformException(code: 'unexpected', message: call.method);
    });

    final initial = CompensationTransactionJournal.decode(jsonEncode(record()));
    await NativeDurableCompensationTransactionJournalStore(
      transactionFileName: 'restore.txn.jsonl',
    ).createExclusive(initial);
    expect(nativeCreateCalls, 1);
    expect(persistedContents, isNotNull);
    expect(persistedContents!, endsWith('\n'));
  });
}
