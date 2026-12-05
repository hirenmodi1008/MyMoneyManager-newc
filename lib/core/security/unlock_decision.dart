import 'biometric_auth_service.dart';

/// The next step for an app lock screen. Fallback verification is deliberately
/// delegated to a separate master-credential/recovery flow.
enum UnlockDecision { unlocked, requireFallback }

class UnlockCoordinator {
  UnlockCoordinator(this._biometrics);

  final BiometricAuthService _biometrics;

  Future<UnlockDecision> attemptBiometric() async {
    final result = await _biometrics.authenticate();
    return result == BiometricStatus.authenticated
        ? UnlockDecision.unlocked
        : UnlockDecision.requireFallback;
  }
}
