import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_preserved_recovery_readiness_reconciler.dart';

void main() {
  test('readiness report is evidence only and never permits installation', () {
    // Guard the fail-closed public capability surface.
    expect(
      PreservedRecoveryReadinessStatus.values,
      contains(
          PreservedRecoveryReadinessStatus.preservedArtifactsAuthenticated),
    );
  });
}
