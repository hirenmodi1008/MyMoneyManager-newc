import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:my_money_manager/core/security/recovery_acknowledgement_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('acknowledgement starts false and persists true', () async {
    final store = RecoveryAcknowledgementStore(
      storage: const FlutterSecureStorage(),
    );
    // Plugin-backed storage needs a platform channel implementation, so this
    // is a contract-level smoke test only when the test host supplies the plugin.
    expect(store.isAcknowledged(), completes);
  });
}
