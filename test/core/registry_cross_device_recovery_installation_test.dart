import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/security/registry_encryption_key_provider.dart';
import 'package:my_money_manager/core/security/registry_recovery_manager.dart';
import 'package:my_money_manager/core/security/pending_recovery_key_store.dart';

class MemoryRegistryKeyStore implements WritableRegistryEncryptionKeyProvider {
  List<int>? value;

  @override
  Future<bool> hasStoredKey() async => value != null;

  @override
  Future<List<int>> getOrCreateKey() async {
    value ??= List<int>.generate(32, (i) => i + 1);
    return List<int>.unmodifiable(value!);
  }

  @override
  Future<void> storeKey(List<int> keyBytes) async {
    if (keyBytes.length != 32) {
      throw ArgumentError('Registry key must be 256 bits.');
    }
    value = List<int>.from(keyBytes);
  }
}

class MemoryPendingRecoveryKeyStore implements PendingRecoveryKeyStore {
  @override
  Future<void> save(String recoveryKey) async {}

  @override
  Future<String?> read() async => null;

  @override
  Future<void> clear() async {}
}

void main() {
  late Directory sourceDirectory;
  late Directory destinationDirectory;

  setUp(() async {
    sourceDirectory = await Directory.systemTemp.createTemp('mmm-reg-source-');
    destinationDirectory =
        await Directory.systemTemp.createTemp('mmm-reg-destination-');
  });

  tearDown(() async {
    if (await sourceDirectory.exists()) {
      await sourceDirectory.delete(recursive: true);
    }
    if (await destinationDirectory.exists()) {
      await destinationDirectory.delete(recursive: true);
    }
  });

  test('installs and authenticates recovery envelope on a clean device',
      () async {
    final sourceStore = MemoryRegistryKeyStore();
    final source = RegistryRecoveryManager(
      keyStore: sourceStore,
      directory: sourceDirectory,
      pendingKeyStore: MemoryPendingRecoveryKeyStore(),
    );
    final expectedKey = await sourceStore.getOrCreateKey();
    final recoveryKey = await source.createRecoveryKey();
    final envelope = await source.exportRecoveryEnvelope();

    final destinationStore = MemoryRegistryKeyStore();
    final destination = RegistryRecoveryManager(
      keyStore: destinationStore,
      directory: destinationDirectory,
      pendingKeyStore: MemoryPendingRecoveryKeyStore(),
    );
    await destination.installAndRecoverOnNewDevice(
      envelopeBytes: envelope,
      recoveryKey: recoveryKey,
    );

    expect(await destinationStore.hasStoredKey(), isTrue);
    expect(destinationStore.value, expectedKey);
    expect(
      await File(
        '${destinationDirectory.path}/profile_registry.recovery',
      ).exists(),
      isTrue,
    );
  });

  test(
      'wrong recovery key removes imported envelope and stores no registry key',
      () async {
    final source = RegistryRecoveryManager(
      keyStore: MemoryRegistryKeyStore(),
      directory: sourceDirectory,
      pendingKeyStore: MemoryPendingRecoveryKeyStore(),
    );
    final recoveryKey = await source.createRecoveryKey();
    final envelope = await source.exportRecoveryEnvelope();
    final wrongKey = recoveryKey.startsWith('A')
        ? 'B${recoveryKey.substring(1)}'
        : 'A${recoveryKey.substring(1)}';

    final destinationStore = MemoryRegistryKeyStore();
    final destination = RegistryRecoveryManager(
      keyStore: destinationStore,
      directory: destinationDirectory,
      pendingKeyStore: MemoryPendingRecoveryKeyStore(),
    );
    await expectLater(
      destination.installAndRecoverOnNewDevice(
        envelopeBytes: envelope,
        recoveryKey: wrongKey,
      ),
      throwsA(anything),
    );

    expect(await destinationStore.hasStoredKey(), isFalse);
    expect(
      await File(
        '${destinationDirectory.path}/profile_registry.recovery',
      ).exists(),
      isFalse,
    );
  });

  test('refuses to overwrite existing registry key or envelope', () async {
    final source = RegistryRecoveryManager(
      keyStore: MemoryRegistryKeyStore(),
      directory: sourceDirectory,
      pendingKeyStore: MemoryPendingRecoveryKeyStore(),
    );
    final recoveryKey = await source.createRecoveryKey();
    final envelope = await source.exportRecoveryEnvelope();

    final existingStore = MemoryRegistryKeyStore()
      ..value = List<int>.filled(32, 88);
    final existingDestination = RegistryRecoveryManager(
      keyStore: existingStore,
      directory: destinationDirectory,
      pendingKeyStore: MemoryPendingRecoveryKeyStore(),
    );
    await expectLater(
      existingDestination.installAndRecoverOnNewDevice(
        envelopeBytes: envelope,
        recoveryKey: recoveryKey,
      ),
      throwsA(isA<StateError>()),
    );
    expect(existingStore.value, List<int>.filled(32, 88));

    final emptyStore = MemoryRegistryKeyStore();
    final occupiedDestination = RegistryRecoveryManager(
      keyStore: emptyStore,
      directory: destinationDirectory,
      pendingKeyStore: MemoryPendingRecoveryKeyStore(),
    );
    await occupiedDestination.importRecoveryEnvelope(envelope);
    await expectLater(
      occupiedDestination.installAndRecoverOnNewDevice(
        envelopeBytes: envelope,
        recoveryKey: recoveryKey,
      ),
      throwsA(isA<StateError>()),
    );
    expect(await occupiedDestination.hasStoredKey(), isFalse);
  });
}
