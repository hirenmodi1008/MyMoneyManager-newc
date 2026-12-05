import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/encrypted_file_profile_registry_store.dart';
import 'package:my_money_manager/core/security/registry_encryption_key_provider.dart';
import 'package:my_money_manager/features/profiles/domain/profile.dart';

class _ImportTestKeyProvider implements WritableRegistryEncryptionKeyProvider {
  _ImportTestKeyProvider(this.key, {this.present = true});
  final List<int> key;
  bool present;
  int getOrCreateCalls = 0;

  @override
  Future<List<int>> getOrCreateKey() async {
    getOrCreateCalls++;
    present = true;
    return List<int>.unmodifiable(key);
  }

  @override
  Future<bool> hasStoredKey() async => present;

  @override
  Future<void> storeKey(List<int> keyBytes) async {
    present = true;
  }
}

void main() {
  late Directory sourceDirectory;
  late Directory destinationDirectory;
  final key = List<int>.generate(32, (index) => (index * 11) % 256);

  setUp(() async {
    sourceDirectory =
        await Directory.systemTemp.createTemp('mmm-registry-import-source-');
    destinationDirectory =
        await Directory.systemTemp.createTemp('mmm-registry-import-target-');
  });

  tearDown(() async {
    if (await sourceDirectory.exists()) {
      await sourceDirectory.delete(recursive: true);
    }
    if (await destinationDirectory.exists()) {
      await destinationDirectory.delete(recursive: true);
    }
  });

  test('imports a valid encrypted snapshot on a clean destination', () async {
    final source = EncryptedFileProfileRegistryStore(
      keyProvider: _ImportTestKeyProvider(key),
      directory: sourceDirectory,
    );
    final expected = [
      FinanceProfile(
        id: 'portable-profile',
        name: 'Personal',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
      FinanceProfile(
        id: 'portable-archived',
        name: 'Old profile',
        createdAt: DateTime.utc(2025, 2, 1),
        isArchived: true,
      ),
    ];
    await source.writeAll(expected);
    final snapshot = await source.exportEncryptedSnapshot();

    final destination = EncryptedFileProfileRegistryStore(
      keyProvider: _ImportTestKeyProvider(key),
      directory: destinationDirectory,
    );
    await destination.importEncryptedSnapshot(snapshot);

    final actual = await destination.readAll();
    expect(actual.map((profile) => profile.id).toList(),
        expected.map((profile) => profile.id).toList());
    expect(actual.last.isArchived, isTrue);
  });

  test('rejects a snapshot authenticated by a different registry key',
      () async {
    final source = EncryptedFileProfileRegistryStore(
      keyProvider: _ImportTestKeyProvider(key),
      directory: sourceDirectory,
    );
    await source.writeAll([
      FinanceProfile(
        id: 'portable-profile',
        name: 'Personal',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]);
    final snapshot = await source.exportEncryptedSnapshot();
    final wrongKey = List<int>.generate(32, (index) => (index + 91) % 256);
    final destination = EncryptedFileProfileRegistryStore(
      keyProvider: _ImportTestKeyProvider(wrongKey),
      directory: destinationDirectory,
    );

    await expectLater(
      destination.importEncryptedSnapshot(snapshot),
      throwsA(anything),
    );
    expect(
      await File('${destinationDirectory.path}/profile_registry.mmr').exists(),
      isFalse,
    );
    expect(
      await destinationDirectory
          .list(followLinks: false)
          .where((entity) => entity.path.endsWith('.tmp'))
          .isEmpty,
      isTrue,
    );
  });

  test('refuses to overwrite an existing registry file', () async {
    final source = EncryptedFileProfileRegistryStore(
      keyProvider: _ImportTestKeyProvider(key),
      directory: sourceDirectory,
    );
    await source.writeAll([
      FinanceProfile(
        id: 'source-profile',
        name: 'Source',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]);
    final snapshot = await source.exportEncryptedSnapshot();

    final destination = EncryptedFileProfileRegistryStore(
      keyProvider: _ImportTestKeyProvider(key),
      directory: destinationDirectory,
    );
    final existing = FinanceProfile(
      id: 'destination-profile',
      name: 'Keep this profile',
      createdAt: DateTime.utc(2026, 12, 2),
    );
    await destination.writeAll([existing]);

    await expectLater(
      destination.importEncryptedSnapshot(snapshot),
      throwsA(isA<StateError>()),
    );
    expect((await destination.readAll()).single.name, existing.name);
  });

  test('does not generate a registry key when none was recovered', () async {
    final source = EncryptedFileProfileRegistryStore(
      keyProvider: _ImportTestKeyProvider(key),
      directory: sourceDirectory,
    );
    await source.writeAll([
      FinanceProfile(
        id: 'portable-profile',
        name: 'Personal',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]);
    final snapshot = await source.exportEncryptedSnapshot();
    final provider = _ImportTestKeyProvider(key, present: false);
    final destination = EncryptedFileProfileRegistryStore(
      keyProvider: provider,
      directory: destinationDirectory,
    );

    await expectLater(
      destination.importEncryptedSnapshot(snapshot),
      throwsA(isA<StateError>()),
    );
    expect(provider.getOrCreateCalls, 0);
    expect(provider.present, isFalse);
    expect(
      await File('${destinationDirectory.path}/profile_registry.mmr').exists(),
      isFalse,
    );
  });

  test('rejects malformed bytes without creating a registry file', () async {
    final destination = EncryptedFileProfileRegistryStore(
      keyProvider: _ImportTestKeyProvider(key),
      directory: destinationDirectory,
    );
    await expectLater(
      destination.importEncryptedSnapshot([0x4d, 0x4d, 0x50]),
      throwsA(isA<FormatException>()),
    );
    expect(
      await File('${destinationDirectory.path}/profile_registry.mmr').exists(),
      isFalse,
    );
  });
}
