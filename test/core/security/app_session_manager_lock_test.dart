import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:local_auth/local_auth.dart';
import 'package:my_money_manager/core/security/app_session_manager.dart';
import 'package:my_money_manager/core/security/biometric_auth_service.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('does not unlock when database cleanup fails', () async {
    var cleanupCalls = 0;
    final manager = AppSessionManager(
      credentials: _FakeCredentials(),
      biometrics: BiometricAuthService(authenticator: _FakeAuthenticator()),
      inactivityTimeout: Duration.zero,
      onLock: () async {
        cleanupCalls++;
        throw StateError('Injected database close failure');
      },
    );
    addTearDown(manager.dispose);

    expect(await manager.unlockWithMasterPassword('anything'), isTrue);
    manager.lock(reason: AppLockReason.background);

    expect(manager.isLocked, isTrue);
    expect(await manager.unlockWithMasterPassword('anything'), isFalse);
    expect(manager.isLocked, isTrue);
    expect(cleanupCalls, 1);
  });

  test(
      'background lifecycle transition locks and waits for cleanup before unlock',
      () async {
    final cleanup = Completer<void>();
    var cleanupCalls = 0;
    final manager = AppSessionManager(
      credentials: _FakeCredentials(),
      biometrics: BiometricAuthService(authenticator: _FakeAuthenticator()),
      inactivityTimeout: Duration.zero,
      onLock: () {
        cleanupCalls++;
        return cleanup.future;
      },
    );
    addTearDown(manager.dispose);

    expect(await manager.unlockWithMasterPassword('anything'), isTrue);
    manager.didChangeAppLifecycleState(AppLifecycleState.paused);
    manager.didChangeAppLifecycleState(AppLifecycleState.resumed);

    expect(manager.isLocked, isTrue);
    expect(cleanupCalls, 1);
    final unlock = manager.unlockWithMasterPassword('anything');
    await Future<void>.delayed(Duration.zero);
    expect(manager.isLocked, isTrue);
    cleanup.complete();
    expect(await unlock, isTrue);
    expect(manager.isLocked, isFalse);
  });

  test('coalesces repeated lifecycle lock notifications into one cleanup',
      () async {
    final cleanup = Completer<void>();
    var cleanupCalls = 0;
    final manager = AppSessionManager(
      credentials: _FakeCredentials(),
      biometrics: BiometricAuthService(authenticator: _FakeAuthenticator()),
      inactivityTimeout: Duration.zero,
      onLock: () {
        cleanupCalls++;
        return cleanup.future;
      },
    );
    addTearDown(manager.dispose);

    expect(await manager.unlockWithMasterPassword('anything'), isTrue);
    manager.lock(reason: AppLockReason.background);
    manager.lock(reason: AppLockReason.background);
    manager.lock(reason: AppLockReason.background);

    expect(cleanupCalls, 1);
    cleanup.complete();
    await Future<void>.delayed(Duration.zero);
    expect(manager.isLocked, isTrue);
  });
}

class _FakeCredentials extends MasterCredentialService {
  _FakeCredentials() : super(store: _MemoryCredentialStore());
  @override
  Future<bool> verify(String password) async => true;
}

class _MemoryCredentialStore implements MasterCredentialStore {
  @override
  Future<String?> readRecord() async => null;
  @override
  Future<void> writeRecord(String record) async {}
  @override
  Future<void> deleteRecord() async {}
}

class _FakeAuthenticator implements BiometricAuthenticator {
  @override
  Future<bool> authenticate({required String reason}) async => false;
  @override
  Future<bool> canCheckBiometrics() async => false;
  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => [];
  @override
  Future<bool> isDeviceSupported() async => false;
}
