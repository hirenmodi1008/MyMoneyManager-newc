import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/encrypted_file_profile_registry_store.dart';
import 'package:my_money_manager/core/profiles/profile_registry_snapshot_installation_service.dart';
import 'package:my_money_manager/core/security/pending_recovery_key_store.dart';
import 'package:my_money_manager/core/security/registry_encryption_key_provider.dart';
import 'package:my_money_manager/core/security/registry_recovery_manager.dart';
import 'package:my_money_manager/features/profiles/domain/profile.dart';

class _MemoryRegistryKeyProvider
    implements WritableRegistryEncryptionKeyProvider {
  List<int>? _key;
  int get createCalls => _createCalls;
  int _createCalls = 0;
  bool failAfterNextStore = false;

  @override
  Future<bool> hasStoredKey() async => _key != null;

  @override
  Future<List<int>> getOrCreateKey() async {
    _createCalls++;
    return _key ??= List<int>.generate(32, (i) => (i * 7 + 3) % 256);
  }

  @override
  Future<void> storeKey(List<int> keyBytes) async {
    if (keyBytes.length != 32) throw ArgumentError('key length');
    if (_key != null) throw StateError('key already exists');
    _key = List<int>.from(keyBytes);
    if (failAfterNextStore) {
      failAfterNextStore = false;
      throw StateError('Injected interruption after secure key persistence.');
    }
  }
}

class _FailOnceRegistryStore extends EncryptedFileProfileRegistryStore {
  _FailOnceRegistryStore({required super.keyProvider, required super.directory});
  bool failNextImport = true;
  @override
  Future<void> importEncryptedSnapshot(List<int> bytes) async {
    if (failNextImport) {
      failNextImport = false;
      throw StateError('Injected interruption before registry promotion.');
    }
    await super.importEncryptedSnapshot(bytes);
  }
}

class _MemoryPendingKeyStore implements PendingRecoveryKeyStore {
  String? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> save(String recoveryKey) async => value = recoveryKey;
}

void main() {
  late Directory sourceDirectory;
  late Directory destinationDirectory;
  late _MemoryRegistryKeyProvider sourceKeys;
  late _MemoryRegistryKeyProvider destinationKeys;
  late RegistryRecoveryManager sourceRecovery;
  late EncryptedFileProfileRegistryStore sourceStore;

  setUp(() async {
    sourceDirectory =
        await Directory.systemTemp.createTemp('mmm-registry-install-src-');
    destinationDirectory =
        await Directory.systemTemp.createTemp('mmm-registry-install-dst-');
    sourceKeys = _MemoryRegistryKeyProvider();
    destinationKeys = _MemoryRegistryKeyProvider();
    sourceRecovery = RegistryRecoveryManager(
      keyStore: sourceKeys,
      directory: sourceDirectory,
      pendingKeyStore: _MemoryPendingKeyStore(),
    );
    sourceStore = EncryptedFileProfileRegistryStore(
      keyProvider: sourceKeys,
      directory: sourceDirectory,
    );
  });

  tearDown(() async {
    if (await sourceDirectory.exists()) {
      await sourceDirectory.delete(recursive: true);
    }
    if (await destinationDirectory.exists()) {
      await destinationDirectory.delete(recursive: true);
    }
  });

  test('recovers registry key and installs profile snapshot on a clean device',
      () async {
    await sourceStore.writeAll([
      FinanceProfile(
        id: 'profile-portable',
        name: 'Personal',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]);
    final recoveryKey = await sourceRecovery.createRecoveryKey();
    final recoveryEnvelope = await sourceRecovery.exportRecoveryEnvelope();
    final snapshot =
        await sourceStore.exportProfileEncryptedSnapshot('profile-portable');

    final destinationRecovery = RegistryRecoveryManager(
      keyStore: destinationKeys,
      directory: destinationDirectory,
      pendingKeyStore: _MemoryPendingKeyStore(),
    );
    final destinationStore = EncryptedFileProfileRegistryStore(
      keyProvider: destinationKeys,
      directory: destinationDirectory,
    );
    final installer = ProfileRegistrySnapshotInstallationService(
      recoveryManager: destinationRecovery,
      registryStore: destinationStore,
    );

    await installer.installOnNewDevice(
      recoveryEnvelopeBytes: recoveryEnvelope,
      recoveryKey: recoveryKey,
      encryptedProfileSnapshot: snapshot,
      expectedProfileId: 'profile-portable',
    );

    expect(await destinationKeys.hasStoredKey(), isTrue);
    expect((await destinationStore.readAll()).single.name, 'Personal');
  });

  test('resumes after recovery envelope was persisted but key was not', () async {
    await sourceStore.writeAll([FinanceProfile(id: 'profile-portable', name: 'Personal', createdAt: DateTime.utc(2026, 12, 3))]);
    final recoveryKey = await sourceRecovery.createRecoveryKey();
    final envelope = await sourceRecovery.exportRecoveryEnvelope();
    final snapshot = await sourceStore.exportProfileEncryptedSnapshot('profile-portable');
    final recovery = RegistryRecoveryManager(keyStore: destinationKeys, directory: destinationDirectory, pendingKeyStore: _MemoryPendingKeyStore());
    await recovery.importRecoveryEnvelope(envelope);

    // Recreate all service objects to model an app process restart.
    final restartedRecovery = RegistryRecoveryManager(keyStore: destinationKeys, directory: destinationDirectory, pendingKeyStore: _MemoryPendingKeyStore());
    final registry = EncryptedFileProfileRegistryStore(keyProvider: destinationKeys, directory: destinationDirectory);
    final installer = ProfileRegistrySnapshotInstallationService(recoveryManager: restartedRecovery, registryStore: registry);
    await installer.installOnNewDevice(recoveryEnvelopeBytes: envelope, recoveryKey: recoveryKey, encryptedProfileSnapshot: snapshot, expectedProfileId: 'profile-portable');
    expect(await destinationKeys.hasStoredKey(), isTrue);
    expect((await registry.readAll()).single.id, 'profile-portable');
  });

  test('resumes after secure key persisted but operation was interrupted', () async {
    await sourceStore.writeAll([FinanceProfile(id: 'profile-portable', name: 'Personal', createdAt: DateTime.utc(2026, 12, 3))]);
    final recoveryKey = await sourceRecovery.createRecoveryKey();
    final envelope = await sourceRecovery.exportRecoveryEnvelope();
    final snapshot = await sourceStore.exportProfileEncryptedSnapshot('profile-portable');
    destinationKeys.failAfterNextStore = true;
    final recovery = RegistryRecoveryManager(keyStore: destinationKeys, directory: destinationDirectory, pendingKeyStore: _MemoryPendingKeyStore());
    final registry = EncryptedFileProfileRegistryStore(keyProvider: destinationKeys, directory: destinationDirectory);
    final installer = ProfileRegistrySnapshotInstallationService(recoveryManager: recovery, registryStore: registry);
    await expectLater(installer.installOnNewDevice(recoveryEnvelopeBytes: envelope, recoveryKey: recoveryKey, encryptedProfileSnapshot: snapshot, expectedProfileId: 'profile-portable'), throwsStateError);
    expect(await destinationKeys.hasStoredKey(), isTrue);
    expect(await registry.hasEncryptedSnapshot(), isFalse);
    final restartedRecovery = RegistryRecoveryManager(keyStore: destinationKeys, directory: destinationDirectory, pendingKeyStore: _MemoryPendingKeyStore());
    final restartedRegistry = EncryptedFileProfileRegistryStore(keyProvider: destinationKeys, directory: destinationDirectory);
    final restartedInstaller = ProfileRegistrySnapshotInstallationService(recoveryManager: restartedRecovery, registryStore: restartedRegistry);
    await restartedInstaller.installOnNewDevice(recoveryEnvelopeBytes: envelope, recoveryKey: recoveryKey, encryptedProfileSnapshot: snapshot, expectedProfileId: 'profile-portable');
    expect((await restartedRegistry.readAll()).single.id, 'profile-portable');
  });

  test('resumes after key install when registry snapshot promotion fails', () async {
    await sourceStore.writeAll([FinanceProfile(id: 'profile-portable', name: 'Personal', createdAt: DateTime.utc(2026, 12, 3))]);
    final recoveryKey = await sourceRecovery.createRecoveryKey();
    final envelope = await sourceRecovery.exportRecoveryEnvelope();
    final snapshot = await sourceStore.exportProfileEncryptedSnapshot('profile-portable');
    final recovery = RegistryRecoveryManager(keyStore: destinationKeys, directory: destinationDirectory, pendingKeyStore: _MemoryPendingKeyStore());
    final registry = _FailOnceRegistryStore(keyProvider: destinationKeys, directory: destinationDirectory);
    final installer = ProfileRegistrySnapshotInstallationService(recoveryManager: recovery, registryStore: registry);
    await expectLater(installer.installOnNewDevice(recoveryEnvelopeBytes: envelope, recoveryKey: recoveryKey, encryptedProfileSnapshot: snapshot, expectedProfileId: 'profile-portable'), throwsStateError);
    expect(await destinationKeys.hasStoredKey(), isTrue);
    expect(await registry.hasEncryptedSnapshot(), isFalse);
    final restartedRecovery = RegistryRecoveryManager(keyStore: destinationKeys, directory: destinationDirectory, pendingKeyStore: _MemoryPendingKeyStore());
    final restartedRegistry = EncryptedFileProfileRegistryStore(keyProvider: destinationKeys, directory: destinationDirectory);
    final restartedInstaller = ProfileRegistrySnapshotInstallationService(recoveryManager: restartedRecovery, registryStore: restartedRegistry);
    await restartedInstaller.installOnNewDevice(recoveryEnvelopeBytes: envelope, recoveryKey: recoveryKey, encryptedProfileSnapshot: snapshot, expectedProfileId: 'profile-portable');
    expect((await restartedRegistry.readAll()).single.id, 'profile-portable');
  });

  test('repeated install is idempotent only for the exact installed snapshot', () async {
    await sourceStore.writeAll([FinanceProfile(id: 'profile-portable', name: 'Personal', createdAt: DateTime.utc(2026, 12, 3))]);
    final recoveryKey = await sourceRecovery.createRecoveryKey();
    final envelope = await sourceRecovery.exportRecoveryEnvelope();
    final snapshot = await sourceStore.exportProfileEncryptedSnapshot('profile-portable');
    final recovery = RegistryRecoveryManager(keyStore: destinationKeys, directory: destinationDirectory, pendingKeyStore: _MemoryPendingKeyStore());
    final registry = EncryptedFileProfileRegistryStore(keyProvider: destinationKeys, directory: destinationDirectory);
    final installer = ProfileRegistrySnapshotInstallationService(recoveryManager: recovery, registryStore: registry);
    await installer.installOnNewDevice(recoveryEnvelopeBytes: envelope, recoveryKey: recoveryKey, encryptedProfileSnapshot: snapshot, expectedProfileId: 'profile-portable');
    await installer.installOnNewDevice(recoveryEnvelopeBytes: envelope, recoveryKey: recoveryKey, encryptedProfileSnapshot: snapshot, expectedProfileId: 'profile-portable');
    expect((await registry.readAll()).single.id, 'profile-portable');
  });

  test('wrong recovery key does not install a registry key or snapshot',
      () async {
    await sourceStore.writeAll([
      FinanceProfile(
        id: 'profile-portable',
        name: 'Personal',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]);
    await sourceRecovery.createRecoveryKey();
    final recoveryEnvelope = await sourceRecovery.exportRecoveryEnvelope();
    final snapshot =
        await sourceStore.exportProfileEncryptedSnapshot('profile-portable');

    final destinationRecovery = RegistryRecoveryManager(
      keyStore: destinationKeys,
      directory: destinationDirectory,
      pendingKeyStore: _MemoryPendingKeyStore(),
    );
    final installer = ProfileRegistrySnapshotInstallationService(
      recoveryManager: destinationRecovery,
      registryStore: EncryptedFileProfileRegistryStore(
        keyProvider: destinationKeys,
        directory: destinationDirectory,
      ),
    );

    await expectLater(
      installer.installOnNewDevice(
        recoveryEnvelopeBytes: recoveryEnvelope,
        recoveryKey: 'A' * 43,
        encryptedProfileSnapshot: snapshot,
        expectedProfileId: 'profile-portable',
      ),
      throwsA(anything),
    );
    expect(await destinationKeys.hasStoredKey(), isFalse);
    expect(
      await File(
        '${destinationDirectory.path}/profile_registry.mmr',
      ).exists(),
      isFalse,
    );
  });

  test('existing registry snapshot blocks installation before key persistence',
      () async {
    final existingRegistry = File(
      '${destinationDirectory.path}/profile_registry.mmr',
    );
    await existingRegistry.writeAsBytes([1, 2, 3], flush: true);

    final destinationRecovery = RegistryRecoveryManager(
      keyStore: destinationKeys,
      directory: destinationDirectory,
      pendingKeyStore: _MemoryPendingKeyStore(),
    );
    final installer = ProfileRegistrySnapshotInstallationService(
      recoveryManager: destinationRecovery,
      registryStore: EncryptedFileProfileRegistryStore(
        keyProvider: destinationKeys,
        directory: destinationDirectory,
      ),
    );

    await expectLater(
      installer.installOnNewDevice(
        recoveryEnvelopeBytes: [1],
        recoveryKey: 'A' * 43,
        encryptedProfileSnapshot: [1],
        expectedProfileId: 'profile-one',
      ),
      throwsA(anything),
    );

    expect(await destinationKeys.hasStoredKey(), isFalse);
    expect(await existingRegistry.readAsBytes(), [1, 2, 3]);
    expect(
      await File(
        '${destinationDirectory.path}/profile_registry.recovery',
      ).exists(),
      isFalse,
    );
  });

  test('snapshot profile mismatch leaves destination untouched', () async {
    await sourceStore.writeAll([
      FinanceProfile(
        id: 'profile-one',
        name: 'One',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]);
    final recoveryKey = await sourceRecovery.createRecoveryKey();
    final recoveryEnvelope = await sourceRecovery.exportRecoveryEnvelope();
    final snapshot =
        await sourceStore.exportProfileEncryptedSnapshot('profile-one');

    final destinationRecovery = RegistryRecoveryManager(
      keyStore: destinationKeys,
      directory: destinationDirectory,
      pendingKeyStore: _MemoryPendingKeyStore(),
    );
    final installer = ProfileRegistrySnapshotInstallationService(
      recoveryManager: destinationRecovery,
      registryStore: EncryptedFileProfileRegistryStore(
        keyProvider: destinationKeys,
        directory: destinationDirectory,
      ),
    );

    await expectLater(
      installer.installOnNewDevice(
        recoveryEnvelopeBytes: recoveryEnvelope,
        recoveryKey: recoveryKey,
        encryptedProfileSnapshot: snapshot,
        expectedProfileId: 'profile-two',
      ),
      throwsA(anything),
    );
    expect(await destinationKeys.hasStoredKey(), isFalse);
    expect(
      await File(
        '${destinationDirectory.path}/profile_registry.recovery',
      ).exists(),
      isFalse,
    );
    expect(
      await File(
        '${destinationDirectory.path}/profile_registry.mmr',
      ).exists(),
      isFalse,
    );
  });

  test('serializes simultaneous installers targeting the same snapshot',
      () async {
    await sourceStore.writeAll([
      FinanceProfile(
        id: 'profile-portable',
        name: 'Personal',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]);
    final recoveryKey = await sourceRecovery.createRecoveryKey();
    final envelope = await sourceRecovery.exportRecoveryEnvelope();
    final snapshot =
        await sourceStore.exportProfileEncryptedSnapshot('profile-portable');

    ProfileRegistrySnapshotInstallationService makeInstaller() {
      return ProfileRegistrySnapshotInstallationService(
        recoveryManager: RegistryRecoveryManager(
          keyStore: destinationKeys,
          directory: destinationDirectory,
          pendingKeyStore: _MemoryPendingKeyStore(),
        ),
        registryStore: EncryptedFileProfileRegistryStore(
          keyProvider: destinationKeys,
          directory: destinationDirectory,
        ),
      );
    }

    final first = makeInstaller();
    final second = makeInstaller();
    await Future.wait([
      first.installOnNewDevice(
        recoveryEnvelopeBytes: envelope,
        recoveryKey: recoveryKey,
        encryptedProfileSnapshot: snapshot,
        expectedProfileId: 'profile-portable',
      ),
      second.installOnNewDevice(
        recoveryEnvelopeBytes: envelope,
        recoveryKey: recoveryKey,
        encryptedProfileSnapshot: snapshot,
        expectedProfileId: 'profile-portable',
      ),
    ]);

    final installed = await EncryptedFileProfileRegistryStore(
      keyProvider: destinationKeys,
      directory: destinationDirectory,
    ).readAll();
    expect(installed, hasLength(1));
    expect(installed.single.id, 'profile-portable');
  });

  test('installation lock is released when the guarded operation fails',
      () async {
    final firstStore = EncryptedFileProfileRegistryStore(
      keyProvider: destinationKeys,
      directory: destinationDirectory,
    );
    final secondStore = EncryptedFileProfileRegistryStore(
      keyProvider: destinationKeys,
      directory: destinationDirectory,
    );

    await expectLater(
      firstStore.withSnapshotInstallationLock<void>(() async {
        throw StateError('Injected failure while holding installation lock.');
      }),
      throwsA(isA<StateError>()),
    );

    var entered = false;
    await secondStore.withSnapshotInstallationLock<void>(() async {
      entered = true;
    });
    expect(entered, isTrue);
  });
}
