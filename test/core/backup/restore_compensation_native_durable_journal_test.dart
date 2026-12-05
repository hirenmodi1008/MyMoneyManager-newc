import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_native_capabilities.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
}
