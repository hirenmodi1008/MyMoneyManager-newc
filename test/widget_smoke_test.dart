import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/security/app_session_manager.dart';
import 'package:my_money_manager/core/security/biometric_auth_service.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/features/security/presentation/app_session_gate.dart';

class _MemoryCredentialStore implements MasterCredentialStore {
  String? record;

  @override
  Future<void> deleteRecord() async => record = null;

  @override
  Future<String?> readRecord() async => record;

  @override
  Future<void> writeRecord(String value) async => record = value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('fresh-install startup presents master-password setup',
      (tester) async {
    final credentials = MasterCredentialService(
      store: _MemoryCredentialStore(),
      derivation: Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 1000,
        bits: 256,
      ),
    );
    final session = AppSessionManager(
      credentials: credentials,
      biometrics: BiometricAuthService(),
      lockOnBackground: false,
    );
    addTearDown(session.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AppSessionGate(
          credentials: credentials,
          session: session,
          hasExistingProfileRegistry: () async => false,
          onUnlocked: () {},
          child: const Scaffold(body: Text('Dashboard')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome to My Money Manager'), findsOneWidget);
    expect(find.text('Create master password'), findsOneWidget);
    expect(
      find.text('Unlock to open your financial workspace.'),
      findsNothing,
    );
    expect(find.text('Dashboard'), findsNothing);
  });
}
