import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/profile_database_operation_gate.dart';

void main() {
  group('ProfileDatabaseOperationGate', () {
    test(
        'waits for an in-flight transaction before closing the native database',
        () async {
      final gate = ProfileDatabaseOperationGate();
      final operation = Completer<void>();
      var nativeClosed = false;

      final transaction = gate.run(() async {
        await operation.future;
      });
      expect(gate.activeOperations, 1);

      final closing = gate.close(() async {
        nativeClosed = true;
      });
      expect(gate.isClosing, isTrue);
      expect(nativeClosed, isFalse);
      await expectLater(
        gate.run(() async {}),
        throwsA(isA<StateError>()),
      );

      operation.complete();
      await transaction;
      await closing;

      expect(nativeClosed, isTrue);
      expect(gate.activeOperations, 0);
      expect(gate.isClosed, isTrue);
    });

    test('coalesces concurrent close requests into one native close', () async {
      final gate = ProfileDatabaseOperationGate();
      final closeSignal = Completer<void>();
      var closeCalls = 0;

      Future<void> nativeClose() async {
        closeCalls++;
        await closeSignal.future;
      }

      final first = gate.close(nativeClose);
      final second = gate.close(nativeClose);
      expect(identical(first, second), isTrue);
      expect(closeCalls, 1);

      closeSignal.complete();
      await Future.wait([first, second]);
      expect(closeCalls, 1);
      expect(gate.isClosed, isTrue);
    });

    test('releases the operation slot when a database operation fails',
        () async {
      final gate = ProfileDatabaseOperationGate();

      await expectLater(
        gate.run<void>(() async => throw StateError('Injected write failure')),
        throwsA(isA<StateError>()),
      );

      expect(gate.activeOperations, 0);
      var closed = false;
      await gate.close(() async {
        closed = true;
      });
      expect(closed, isTrue);
    });

    test('waits for every active operation before closing', () async {
      final gate = ProfileDatabaseOperationGate();
      final firstWork = Completer<void>();
      final secondWork = Completer<void>();
      final first = gate.run(() async => firstWork.future);
      final second = gate.run(() async => secondWork.future);
      var nativeCloseCalls = 0;

      final closing = gate.close(() async {
        nativeCloseCalls++;
      });
      expect(gate.activeOperations, 2);
      expect(nativeCloseCalls, 0);

      firstWork.complete();
      await first;
      expect(gate.activeOperations, 1);
      expect(nativeCloseCalls, 0);

      secondWork.complete();
      await second;
      await closing;
      expect(nativeCloseCalls, 1);
      expect(gate.isClosed, isTrue);
    });

    test('a failed in-flight operation still releases its slot before close',
        () async {
      final gate = ProfileDatabaseOperationGate();
      final failWork = Completer<void>();
      final operation = gate.run<void>(() async {
        await failWork.future;
        throw StateError('injected failure while closing');
      });
      final closing = gate.close(() async {});

      failWork.complete();
      await expectLater(operation, throwsA(isA<StateError>()));
      await closing;

      expect(gate.activeOperations, 0);
      expect(gate.isClosed, isTrue);
    });

    test(
        'native close failure leaves the gate closed to work but allows close retry',
        () async {
      final gate = ProfileDatabaseOperationGate();
      var closeCalls = 0;

      await expectLater(
        gate.close(() async {
          closeCalls++;
          throw StateError('injected native close failure');
        }),
        throwsA(isA<StateError>()),
      );

      expect(gate.isClosing, isTrue);
      expect(gate.isClosed, isFalse);
      expect(gate.activeOperations, 0);
      await expectLater(
        gate.run(() async => 1),
        throwsA(isA<StateError>()),
      );

      await gate.close(() async {
        closeCalls++;
      });

      expect(closeCalls, 2);
      expect(gate.isClosed, isTrue);
      expect(gate.isClosing, isTrue);
    });

    test('rejects every operation after native close completes', () async {
      final gate = ProfileDatabaseOperationGate();
      await gate.close(() async {});

      expect(gate.isClosed, isTrue);
      await expectLater(
        gate.run(() async => 1),
        throwsA(isA<StateError>()),
      );
    });
  });
}
