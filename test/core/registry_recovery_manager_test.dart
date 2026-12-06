import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/security/registry_encryption_key_provider.dart';
import 'package:my_money_manager/core/security/registry_recovery_manager.dart';
import 'package:my_money_manager/core/security/pending_recovery_key_store.dart';

void main() {
  late Directory directory;
  late _MemoryKeyStore keyStore;
  late RegistryRecoveryManager manager;
  late _MemoryPendingKeyStore pendingKeyStore;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('mmm-recovery-test-');
    keyStore = _MemoryKeyStore();
    pendingKeyStore = _MemoryPendingKeyStore();
    manager = RegistryRecoveryManager(
      keyStore: keyStore,
      directory: directory,
      pendingKeyStore: pendingKeyStore,
    );
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('creates an offline key and restores registry key into secure store',
      () async {
    final original = await keyStore.getOrCreateKey();
    final recoveryKey = await manager.createRecoveryKey();
    expect(recoveryKey.length, 43);

    await keyStore.storeKey(List<int>.generate(32, (i) => (i + 9) % 256));
    await manager.recoverWithKey(recoveryKey);
    expect(await keyStore.getOrCreateKey(), original);
  });

  test('keeps an unacknowledged key available after manager recreation',
      () async {
    final key = await manager.createRecoveryKey();
    expect(await manager.pendingRecoveryKey(), key);

    final resumed = RegistryRecoveryManager(
      keyStore: keyStore,
      directory: directory,
      pendingKeyStore: pendingKeyStore,
    );
    expect(await resumed.pendingRecoveryKey(), key);
    await resumed.acknowledgeRecoveryKey();
    expect(await resumed.pendingRecoveryKey(), isNull);
  });

  test('rejects a wrong recovery key without changing secure key', () async {
    await keyStore.getOrCreateKey();
    final recoveryKey = await manager.createRecoveryKey();
    await keyStore.storeKey(List<int>.filled(32, 7));

    final wrong = recoveryKey.startsWith('A')
        ? 'B${recoveryKey.substring(1)}'
        : 'A${recoveryKey.substring(1)}';
    await expectLater(manager.recoverWithKey(wrong), throwsA(anything));
    expect(await keyStore.getOrCreateKey(), List<int>.filled(32, 7));
  });

  test('rejects a tampered recovery envelope', () async {
    await manager.createRecoveryKey();
    final file = File('${directory.path}/profile_registry.recovery');
    final bytes = await file.readAsBytes();
    bytes[bytes.length - 1] ^= 0x01;
    await file.writeAsBytes(bytes, flush: true);
    await expectLater(manager.recoverWithKey('A' * 43), throwsA(anything));
  });

  test('exports and imports an encrypted envelope for device migration',
      () async {
    final original = await keyStore.getOrCreateKey();
    final recoveryKey = await manager.createRecoveryKey();
    final envelope = await manager.exportRecoveryEnvelope();

    final secondDirectory =
        await Directory.systemTemp.createTemp('mmm-recovery-import-');
    addTearDown(() async {
      if (await secondDirectory.exists()) {
        await secondDirectory.delete(recursive: true);
      }
    });
    final secondStore = _MemoryKeyStore();
    final secondManager = RegistryRecoveryManager(
      keyStore: secondStore,
      directory: secondDirectory,
      pendingKeyStore: _MemoryPendingKeyStore(),
    );
    await secondManager.importRecoveryEnvelope(envelope);
    await secondManager.recoverWithKey(recoveryKey);
    expect(await secondStore.getOrCreateKey(), original);
  });

  test('rejects malformed imported envelope and preserves destination',
      () async {
    await expectLater(
      manager.importRecoveryEnvelope(List<int>.filled(10, 0)),
      throwsA(isA<FormatException>()),
    );
    expect(
      await File('${directory.path}/profile_registry.recovery').exists(),
      isFalse,
    );
  });

  test('does not overwrite an existing envelope during import', () async {
    await manager.createRecoveryKey();
    final envelope = await manager.exportRecoveryEnvelope();
    await expectLater(
      manager.importRecoveryEnvelope(envelope),
      throwsStateError,
    );
  });

  test('does not silently replace an existing recovery envelope', () async {
    await manager.createRecoveryKey();
    await expectLater(manager.createRecoveryKey(), throwsStateError);
  });
}

class _MemoryKeyStore implements WritableRegistryEncryptionKeyProvider {
  List<int>? _key;

  @override
  Future<List<int>> getOrCreateKey() async {
    _key ??= List<int>.generate(32, (i) => i);
    return List<int>.unmodifiable(_key!);
  }

  @override
  Future<bool> hasStoredKey() async => _key != null;

  @override
  Future<void> storeKey(List<int> keyBytes) async {
    if (keyBytes.length != 32) throw ArgumentError('Expected 256-bit key');
    _key = List<int>.from(keyBytes);
  }
}

class _MemoryPendingKeyStore implements PendingRecoveryKeyStore {
  String? value;

  @override
  Future<void> save(String recoveryKey) async => value = recoveryKey;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> clear() async => value = null;
}
