import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_installation_approval_gate.dart';

void main() {
  group('RestoreCompensationSelectedReceiptsInstallationApprovalGate', () {
    test('requires a profile-specific explicit approval phrase', () {
      final gate =
          RestoreCompensationSelectedReceiptsInstallationApprovalGate();

      expect(
        gate.requiredPhrase('profile-1'),
        'APPROVE SELECTED RECEIPTS INSTALLATION profile-1',
      );
      expect(
        gate.requiredPhrase('profile-2'),
        isNot(gate.requiredPhrase('profile-1')),
      );
    });
  });
}
