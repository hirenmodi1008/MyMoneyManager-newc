import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('opening an existing profile database wires schema migrations', () {
    final source = File(
      'lib/core/database/sqlcipher_profile_database_factory.dart',
    ).readAsStringSync();

    final openStart = source.indexOf(
      'Future<ProfileDatabaseHandle> _openAndRegister(',
    );
    final createStart = source.indexOf(
      'Future<void> createEmpty(',
      openStart,
    );

    expect(openStart, greaterThanOrEqualTo(0));
    expect(createStart, greaterThan(openStart));

    final existingDatabaseOpen = source.substring(openStart, createStart);
    expect(existingDatabaseOpen, contains('version: schemaVersion'));
    expect(
      existingDatabaseOpen,
      contains('onUpgrade: (database, oldVersion, newVersion)'),
    );
    expect(
      existingDatabaseOpen,
      contains('FinanceSchema.migrate(database, oldVersion, newVersion)'),
    );
  });
}
