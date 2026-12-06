import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/encrypted_file_profile_registry_store.dart';
import 'package:my_money_manager/core/security/registry_encryption_key_provider.dart';
import 'package:my_money_manager/features/profiles/domain/profile.dart';

class SnapshotTestRegistryKeyProvider
    implements WritableRegistryEncryptionKeyProvider {
  SnapshotTestRegistryKeyProvider(this.key);
  final List<int> key;

  @override
  Future<List<int>> getOrCreateKey() async => List<int>.unmodifiable(key);

  @override
  Future<bool> hasStoredKey() async => true;

  @override
  Future<void> storeKey(List<int> keyBytes) async {}
}

void main() {
  late Directory sourceDirectory;
  late Directory destinationDirectory;
  final key = List<int>.generate(32, (index) => (index * 7) % 256);

  setUp(() async {
    sourceDirectory =
        await Directory.systemTemp.createTemp('mmm-registry-snapshot-source-');
    destinationDirectory =
        await Directory.systemTemp.createTemp('mmm-registry-snapshot-target-');
  });

  tearDown(() async {
    if (await sourceDirectory.exists()) {
      await sourceDirectory.delete(recursive: true);
    }
    if (await destinationDirectory.exists()) {
      await destinationDirectory.delete(recursive: true);
    }
  });

  test(
      'exports complete encrypted registry snapshot for cross-device migration',
      () async {
    final source = EncryptedFileProfileRegistryStore(
      keyProvider: SnapshotTestRegistryKeyProvider(key),
      directory: sourceDirectory,
    );
    final active = FinanceProfile(
      id: 'snapshot-active',
      name: 'Personal',
      createdAt: DateTime.utc(2026, 12, 3),
    );
    final archived = FinanceProfile(
      id: 'snapshot-archived',
      name: 'Old Shop',
      createdAt: DateTime.utc(2025, 1, 2),
      isArchived: true,
    );
    await source.writeAll([active, archived]);

    final snapshot = await source.exportEncryptedSnapshot();
    expect(snapshot, isNotEmpty);
    expect(String.fromCharCodes(snapshot), isNot(contains('Personal')));
    expect(String.fromCharCodes(snapshot), isNot(contains('Old Shop')));

    final targetFile = File(
      '${destinationDirectory.path}/profile_registry.mmr',
    );
    await targetFile.writeAsBytes(snapshot, flush: true);
    final destination = EncryptedFileProfileRegistryStore(
      keyProvider: SnapshotTestRegistryKeyProvider(key),
      directory: destinationDirectory,
    );
    final restored = await destination.readAll();

    expect(restored, hasLength(2));
    expect(restored.map((profile) => profile.id).toSet(),
        {'snapshot-active', 'snapshot-archived'});
    expect(
        restored
            .singleWhere((profile) => profile.id == 'snapshot-archived')
            .isArchived,
        isTrue);
  });

  test('exports and authenticates a profile-only encrypted snapshot', () async {
    final source = EncryptedFileProfileRegistryStore(
      keyProvider: SnapshotTestRegistryKeyProvider(key),
      directory: sourceDirectory,
    );
    await source.writeAll([
      FinanceProfile(
        id: 'profile-one',
        name: 'Private One',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
      FinanceProfile(
        id: 'profile-two',
        name: 'Private Two',
        createdAt: DateTime.utc(2026, 12, 2),
      ),
    ]);

    final snapshot = await source.exportProfileEncryptedSnapshot('profile-two');
    expect(snapshot, isNotEmpty);
    expect(String.fromCharCodes(snapshot), isNot(contains('Private One')));
    expect(String.fromCharCodes(snapshot), isNot(contains('Private Two')));
    await source.verifyProfileEncryptedSnapshot(
      snapshot,
      expectedProfileId: 'profile-two',
    );
    await expectLater(
      source.verifyProfileEncryptedSnapshot(
        snapshot,
        expectedProfileId: 'profile-one',
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('does not export metadata for a profile absent from the registry',
      () async {
    final source = EncryptedFileProfileRegistryStore(
      keyProvider: SnapshotTestRegistryKeyProvider(key),
      directory: sourceDirectory,
    );
    await source.writeAll([
      FinanceProfile(
        id: 'only-profile',
        name: 'Only',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]);

    await expectLater(
      source.exportProfileEncryptedSnapshot('missing-profile'),
      throwsA(isA<StateError>()),
    );
  });

  test('refuses to export a tampered registry snapshot', () async {
    final store = EncryptedFileProfileRegistryStore(
      keyProvider: SnapshotTestRegistryKeyProvider(key),
      directory: sourceDirectory,
    );
    await store.writeAll([
      FinanceProfile(
        id: 'snapshot-profile',
        name: 'Private name',
        createdAt: DateTime.utc(2026, 12, 3),
      ),
    ]);
    final file = File('${sourceDirectory.path}/profile_registry.mmr');
    final bytes = await file.readAsBytes();
    bytes[bytes.length - 1] ^= 0x01;
    await file.writeAsBytes(bytes, flush: true);

    await expectLater(
      store.exportEncryptedSnapshot(),
      throwsA(anything),
    );
  });

  test('refuses to export when registry has not been initialized', () async {
    final store = EncryptedFileProfileRegistryStore(
      keyProvider: SnapshotTestRegistryKeyProvider(key),
      directory: sourceDirectory,
    );
    await expectLater(
      store.exportEncryptedSnapshot(),
      throwsA(isA<StateError>()),
    );
  });
}
