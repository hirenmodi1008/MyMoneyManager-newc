import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'biometric_auth_service.dart';
import 'master_credential_service.dart';

enum AppLockReason { initial, background, inactivity, manual }

class AppSessionManager extends ChangeNotifier with WidgetsBindingObserver {
  AppSessionManager({
    required MasterCredentialService credentials,
    required BiometricAuthService biometrics,
    this.inactivityTimeout = const Duration(minutes: 2),
    this.lockOnBackground = true,
    this.onLock,
  })  : _credentials = credentials,
        _biometrics = biometrics {
    WidgetsBinding.instance.addObserver(this);
    _armTimer();
  }

  final MasterCredentialService _credentials;
  final BiometricAuthService _biometrics;
  final Duration inactivityTimeout;
  final bool lockOnBackground;
  final Future<void> Function()? onLock;

  Timer? _idleTimer;
  Future<void>? _lockCleanup;
  bool _isLocked = true;
  bool _isAuthenticating = false;
  bool _disposed = false;
  AppLockReason _reason = AppLockReason.initial;

  bool get isLocked => _isLocked;
  bool get isAuthenticating => _isAuthenticating;
  AppLockReason get lockReason => _reason;

  void recordUserActivity() {
    if (_isLocked || _disposed) return;
    _armTimer();
  }

  void lock({AppLockReason reason = AppLockReason.manual}) {
    if (_disposed) return;
    _idleTimer?.cancel();
    final wasLocked = _isLocked;
    _isLocked = true;
    _reason = reason;

    // Multiple lifecycle notifications can arrive during one lock transition
    // (inactive, paused, detached). Run database cleanup once and share its
    // future rather than starting overlapping close operations.
    if (!wasLocked && _lockCleanup == null) {
      late final Future<void> cleanup;
      cleanup = Future<void>.sync(() async {
        await onLock?.call();
      }).whenComplete(() {
        if (identical(_lockCleanup, cleanup)) _lockCleanup = null;
      });
      _lockCleanup = cleanup;
    }
    notifyListeners();
  }

  Future<bool> unlockWithMasterPassword(String password) async {
    if (_isAuthenticating || _disposed) return false;
    try {
      await _lockCleanup;
    } catch (_) {
      return false;
    }
    _isAuthenticating = true;
    notifyListeners();
    try {
      final valid = await _credentials.verify(password);
      if (!valid || _disposed) return false;
      _completeUnlock();
      return true;
    } finally {
      _isAuthenticating = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Biometric authentication confirms the device user for this UI session.
  /// It does not itself decrypt or release SQLCipher keys.
  Future<BiometricStatus> unlockWithBiometrics() async {
    if (_isAuthenticating || _disposed) return BiometricStatus.failed;
    try {
      await _lockCleanup;
    } catch (_) {
      return BiometricStatus.failed;
    }
    _isAuthenticating = true;
    notifyListeners();
    try {
      final result = await _biometrics.authenticate();
      if (result == BiometricStatus.authenticated && !_disposed) {
        _completeUnlock();
      }
      return result;
    } finally {
      _isAuthenticating = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _completeUnlock() {
    _isLocked = false;
    _reason = AppLockReason.manual;
    _armTimer();
  }

  void _armTimer() {
    _idleTimer?.cancel();
    if (_isLocked || inactivityTimeout <= Duration.zero || _disposed) return;
    _idleTimer = Timer(inactivityTimeout, () {
      lock(reason: AppLockReason.inactivity);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!lockOnBackground) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      lock(reason: AppLockReason.background);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _idleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
