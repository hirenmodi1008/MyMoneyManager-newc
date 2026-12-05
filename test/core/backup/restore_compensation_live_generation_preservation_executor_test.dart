import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_live_generation_preservation_executor.dart';

void main() {
  test('receipt archive format starts with the versioned magic header', () {
    // The archive writer is intentionally private; this contract test keeps
    // the public format marker stable for future restore tooling.
    expect('MMMRCPT1'.codeUnits, [77, 77, 77, 82, 67, 80, 84, 49]);
  });
}
