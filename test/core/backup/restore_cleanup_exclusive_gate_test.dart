import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_cleanup_exclusive_gate.dart';

void main() {
  test('serializes concurrent actions', () async {
    final gate = RestoreCleanupExclusiveGate();
    final firstStarted = Completer<void>();
    final releaseFirst = Completer<void>();
    final order = <String>[];

    final first = gate.run(() async {
      order.add('first-start');
      firstStarted.complete();
      await releaseFirst.future;
      order.add('first-end');
      return 1;
    });

    await firstStarted.future;
    final second = gate.run(() async {
      order.add('second-start');
      return 2;
    });

    await Future<void>.delayed(Duration.zero);
    expect(order, ['first-start']);
    expect(gate.isHeld, isTrue);

    releaseFirst.complete();
    expect(await first, 1);
    expect(await second, 2);
    expect(order, ['first-start', 'first-end', 'second-start']);
    expect(gate.isHeld, isFalse);
  });

  test('releases gate when action throws', () async {
    final gate = RestoreCleanupExclusiveGate();
    await expectLater(
      gate.run<void>(() async => throw StateError('expected')),
      throwsStateError,
    );
    expect(gate.isHeld, isFalse);
    expect(await gate.run(() async => 'available'), 'available');
  });
}
