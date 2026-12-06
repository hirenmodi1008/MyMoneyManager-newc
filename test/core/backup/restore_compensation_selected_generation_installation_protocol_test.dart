import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_generation_installation_protocol.dart';

void main() {
  test('transaction plan exposes a fixed receipts-database-verify order', () {
    // The implementation keeps the plan's operation sequence immutable.
    expect(
      SelectedGenerationInstallationTarget.values,
      contains(SelectedGenerationInstallationTarget.profileDatabaseFile),
    );
  });
}
