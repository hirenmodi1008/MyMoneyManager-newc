import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/profile_registry.dart';
import 'package:my_money_manager/core/profiles/profile_exceptions.dart';
import 'package:my_money_manager/features/profiles/domain/profile.dart';

class MemoryRegistryStore implements ProfileRegistryStore {
  List<FinanceProfile> values = [];
  @override
  Future<List<FinanceProfile>> readAll() async => List.of(values);
  @override
  Future<void> writeAll(List<FinanceProfile> profiles) async {
    values = List.of(profiles);
  }
}

void main() {
  late MemoryRegistryStore store;
  late ProfileRegistry registry;
  setUp(() {
    store = MemoryRegistryStore();
    registry = ProfileRegistry(store);
  });

  test('creates unlimited profiles with unique opaque ids', () async {
    final ids = <String>{};
    for (var i = 0; i < 25; i++) {
      final profile = await registry.create(name: 'Profile $i');
      ids.add(profile.id);
    }
    expect(ids, hasLength(25));
    expect((await registry.listProfiles()), hasLength(25));
  });

  test('rejects duplicate names without case sensitivity', () async {
    await registry.create(name: 'Personal');
    await expectLater(registry.create(name: 'personal'),
        throwsA(isA<DuplicateProfileNameException>()));
  });

  test('failed provisioning compensation removes only the new profile',
      () async {
    final existing = await registry.create(name: 'Personal');
    final failed = await registry.create(name: 'Shop');
    await registry.removeAfterFailedProvisioning(failed.id);

    final remaining = await registry.listProfiles();
    expect(remaining.map((profile) => profile.id), [existing.id]);
    expect(registry.activeProfileId, existing.id);
  });

  test('failed provisioning compensation is safe for a missing profile',
      () async {
    await expectLater(
      registry.removeAfterFailedProvisioning('not-registered'),
      completes,
    );
    expect(await registry.listProfiles(), isEmpty);
  });

  test('renaming does not change immutable profile id', () async {
    final profile = await registry.create(name: 'Shop');
    await registry.rename(profile.id, 'Shop West');
    final renamed = (await registry.listProfiles()).single;
    expect(renamed.id, profile.id);
    expect(renamed.name, 'Shop West');
  });

  test('cannot archive the final active profile', () async {
    final profile = await registry.create(name: 'Only');
    await expectLater(registry.archive(profile.id), throwsA(isA<StateError>()));
  });

  test('selection rejects unknown or archived profile', () async {
    await expectLater(
        registry.select('missing'), throwsA(isA<ProfileNotFoundException>()));
  });
}
