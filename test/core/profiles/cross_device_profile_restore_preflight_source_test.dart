import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // The preflight does not persist registry or key material.
  test('cross-device preflight verifies all portable keys without persistence',
      () {
    final service = File(
      'lib/core/profiles/cross_device_profile_restore_preflight_service.dart',
    ).readAsStringSync();
    final registry = File(
      'lib/core/profiles/profile_registry_snapshot_installation_service.dart',
    ).readAsStringSync();
    final receipts = File(
      'lib/features/finance/data/encrypted_attachment_service.dart',
    ).readAsStringSync();

    expect(service, contains('verifyOnNewDevice('));
    expect(service, contains('unwrapPortableDatabaseKeyEnvelope('));
    expect(service, contains('decryptPortableKeyEnvelope('));
    expect(
        service, contains('databaseKey.fillRange(0, databaseKey.length, 0);'));
    expect(service, contains('receiptKey.fillRange(0, receiptKey.length, 0);'));
    expect(service, contains('hasValidStoredKey()'));

    final decryptStart = receipts.indexOf(
      'Future<List<int>> decryptPortableKeyEnvelope(',
    );
    final decryptEnd = receipts.indexOf(
      '/// Restores a receipt key only when no key exists',
      decryptStart,
    );
    expect(decryptStart, isNonNegative);
    final decryptMethod = receipts.substring(decryptStart, decryptEnd);
    expect(decryptMethod, contains('return List<int>.from(clear);'));
    expect(decryptMethod, isNot(contains('_storage.write(')));

    expect(registry, contains('Future<void> verifyOnNewDevice({'));
    expect(registry, contains('await verifyOnNewDevice('));
  });
}
