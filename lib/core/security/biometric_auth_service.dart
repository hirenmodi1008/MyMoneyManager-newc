import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Platform biometric capability and authentication result.
enum BiometricStatus {
  authenticated,
  notAvailable,
  notEnrolled,
  cancelled,
  failed,
  unavailable,
}

abstract interface class BiometricAuthenticator {
  Future<bool> isDeviceSupported();
  Future<bool> canCheckBiometrics();
  Future<List<BiometricType>> getAvailableBiometrics();
  Future<bool> authenticate({required String reason});
}

class LocalAuthBiometricAuthenticator implements BiometricAuthenticator {
  LocalAuthBiometricAuthenticator({LocalAuthentication? localAuth})
      : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  @override
  Future<bool> isDeviceSupported() => _localAuth.isDeviceSupported();

  @override
  Future<bool> canCheckBiometrics() => _localAuth.canCheckBiometrics;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() =>
      _localAuth.getAvailableBiometrics();

  @override
  Future<bool> authenticate({required String reason}) =>
      _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: false,
        ),
      );
}

class BiometricAuthService {
  BiometricAuthService({BiometricAuthenticator? authenticator})
      : _authenticator = authenticator ?? LocalAuthBiometricAuthenticator();

  final BiometricAuthenticator _authenticator;

  Future<bool> get isAvailable async {
    try {
      final supported = await _authenticator.isDeviceSupported();
      final enrolled = await _authenticator.canCheckBiometrics();
      final methods = await _authenticator.getAvailableBiometrics();
      return supported && enrolled && methods.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Returns a status only. It never reads, decrypts, or releases an app key.
  Future<BiometricStatus> authenticate({
    String reason = 'Unlock My Money Manager',
  }) async {
    try {
      if (!await _authenticator.isDeviceSupported()) {
        return BiometricStatus.notAvailable;
      }
      if (!await _authenticator.canCheckBiometrics()) {
        return BiometricStatus.notEnrolled;
      }
      if ((await _authenticator.getAvailableBiometrics()).isEmpty) {
        return BiometricStatus.notEnrolled;
      }
      final success = await _authenticator.authenticate(reason: reason);
      return success
          ? BiometricStatus.authenticated
          : BiometricStatus.cancelled;
    } on PlatformException catch (error) {
      return switch (error.code) {
        'NotAvailable' || 'notAvailable' => BiometricStatus.notAvailable,
        'NotEnrolled' || 'notEnrolled' => BiometricStatus.notEnrolled,
        'UserCanceled' ||
        'userCanceled' ||
        'SystemCanceled' ||
        'systemCanceled' =>
          BiometricStatus.cancelled,
        _ => BiometricStatus.failed,
      };
    } catch (_) {
      return BiometricStatus.unavailable;
    }
  }
}
