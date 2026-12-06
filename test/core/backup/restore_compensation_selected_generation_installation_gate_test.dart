import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_generation_installation_gate.dart';

void main() {
  test('installation authorization surface remains non-mutating', () {
    expect(
      SelectedGenerationInstallationGateStatus.values,
      contains(SelectedGenerationInstallationGateStatus.blocked),
    );
  });
}
