import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/encrypted_file_profile_registry_store.dart';
import 'package:my_money_manager/core/security/registry_encryption_key_provider.dart';
import 'package:my_money_manager/features/profiles/domain/profile.dart';

class TestRegistryKeyProvider implements RegistryEncryptionKeyProvider {
  TestRegistryKeyProvider(this.key);
  final List<int> key;
  @override
  Future<List<int>> getOrCreateKey() async => key;
}

void main() {
  late Directory directory;
  late EncryptedFileProfileRegistryStore store;
  final key = List<int>.generate(32, (index) => index);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('mmm_registry_test_');
    store = EncryptedFileProfileRegistryStore(
      keyProvider: TestRegistryKeyProvider(key),
      directory: directory,
    );
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('round trips profile metadata through authenticated encryption',
      () async {
    final profile = FinanceProfile(
      id: 'opaque-id-1',
      name: 'Personal Gujarati',
      createdAt: DateTime.utc(2026, 12, 3),
      iconCodePoint: 123,
      colorValue: 0xff6750a4,
    );
    await store.writeAll([profile]);
    final restored = await store.readAll();
    expect(restored, hasLength(1));
    expect(restored.single.id, profile.id);
    expect(restored.single.name, profile.name);
    expect(restored.single.createdAt, profile.createdAt);
    final bytes =
        await File('${directory.path}/profile_registry.mmr').readAsBytes();
    expect(String.fromCharCodes(bytes), isNot(contains('Personal Gujarati')));
  });

  test('rejects a modified encrypted registry', () async {
    await store.writeAll([
      FinanceProfile(
        id: 'opaque-id-2',
        name: 'Shop',
        createdAt: DateTime.utc(2026, 12, 3),
      )
    ]);
    final file = File('${directory.path}/profile_registry.mmr');
    final bytes = await file.readAsBytes();
    bytes[bytes.length - 1] ^= 0x01;
    await file.writeAsBytes(bytes, flush: true);
    await expectLater(store.readAll(), throwsA(anything));
  });

  test('rejects truncated registry', () async {
    final file = File('${directory.path}/profile_registry.mmr');
    await directory.create(recursive: true);
    await file.writeAsBytes([0x4d, 0x4d]);
    await expectLater(store.readAll(), throwsA(isA<FormatException>()));
  });

  test('serializes consecutive writes and retains latest complete value',
      () async {
    final first =
        FinanceProfile(id: 'id-a', name: 'A', createdAt: DateTime.utc(2026));
    final second =
        FinanceProfile(id: 'id-b', name: 'B', createdAt: DateTime.utc(2026));
    await Future.wait([
      store.writeAll([first]),
      store.writeAll([second])
    ]);
    expect((await store.readAll()).single.id, 'id-b');
  });
}
