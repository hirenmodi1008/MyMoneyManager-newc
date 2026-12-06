import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('canonical profile recovery path resolver source contract', () {
    late String source;

    setUpAll(() async {
      source = await File(
        'lib/core/backup/restore_compensation_canonical_profile_path_resolver.dart',
      ).readAsString();
    });

    test('uses the actual app database and receipt storage roots', () {
      expect(source, contains('databaseFilePathForRecovery(profileId)'));
      expect(source, contains('cipher.getDatabasesPath'));
      expect(source, contains('getApplicationDocumentsDirectory'));
      expect(source, contains("'private_receipts'"));
      expect(source, contains('profileId.value'));
    });

    test('requires canonical UUID and exact database path', () {
      expect(source, contains('canonical UUIDv4'));
      expect(source, contains("p_\${profileId.value}.db"));
      expect(source, contains('databasePath != expectedDatabasePath'));
    });

    test('rejects symlinks, missing and special path entries without mutation',
        () {
      expect(source, contains('followLinks: false'));
      expect(source, contains('FileSystemEntityType.directory'));
      expect(source, contains('FileSystemEntityType.file'));
      expect(source, isNot(contains('.create(')));
      expect(source, isNot(contains('.delete(')));
      expect(source, isNot(contains('.rename(')));
    });
  });
}
