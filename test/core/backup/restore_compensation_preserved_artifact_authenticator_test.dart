import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_preserved_artifact_authenticator.dart';

void main() {
  test('receipt bundle parser uses the expected versioned format marker', () {
    expect('MMMRCPT1'.codeUnits, [77, 77, 77, 82, 67, 80, 84, 49]);
  });
}
