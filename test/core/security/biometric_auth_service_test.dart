import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:my_money_manager/core/security/biometric_auth_service.dart';
import 'package:my_money_manager/core/security/unlock_decision.dart';

class FakeAuthenticator implements BiometricAuthenticator {
  FakeAuthenticator({
    this.supported = true,
    this.enrolled = true,
    this.methods = const [BiometricType.fingerprint],
    this.result = true,
  });

  final bool supported;
  final bool enrolled;
  final List<BiometricType> methods;
  final bool result;

  @override
  Future<bool> isDeviceSupported() async => supported;
  @override
  Future<bool> canCheckBiometrics() async => enrolled;
  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => methods;
  @override
  Future<bool> authenticate({required String reason}) async => result;
}

void main() {
  test('reports biometric capability only when enrolled and supported',
      () async {
    final service = BiometricAuthService(
      authenticator: FakeAuthenticator(),
    );
    expect(await service.isAvailable, isTrue);
  });

  test('routes a cancelled biometric attempt to fallback', () async {
    final service = BiometricAuthService(
      authenticator: FakeAuthenticator(result: false),
    );
    final coordinator = UnlockCoordinator(service);
    expect(
      await coordinator.attemptBiometric(),
      UnlockDecision.requireFallback,
    );
  });

  test('routes a successful biometric attempt to unlocked state', () async {
    final service = BiometricAuthService(
      authenticator: FakeAuthenticator(),
    );
    final coordinator = UnlockCoordinator(service);
    expect(
      await coordinator.attemptBiometric(),
      UnlockDecision.unlocked,
    );
  });

  test('returns unavailable when no biometric is enrolled', () async {
    final service = BiometricAuthService(
      authenticator: FakeAuthenticator(enrolled: false, methods: const []),
    );
    expect(
      await service.authenticate(),
      BiometricStatus.notEnrolled,
    );
  });
}
