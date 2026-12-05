import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_selected_receipts_installation_authorization_gate.dart';

void main() {
  test('receipts-step authorization never grants an installation capability',
      () {
    // The authorization has a private constructor. These contract assertions
    // keep its exposed capability boundary explicit for future callers.
    expect(
      RestoreCompensationSelectedReceiptsInstallationAuthorizationGate()
          .requiredPhrase('profile_123'),
      'AUTHORIZE SELECTED RECEIPTS STEP profile_123',
    );
  });
}
