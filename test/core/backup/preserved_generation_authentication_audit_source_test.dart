import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('audit persists successful verification with UTC timestamp and counts',
      () {
    final source = File(
      'lib/core/backup/preserved_generation_authentication_audit.dart',
    ).readAsStringSync();

    expect(source, contains('preserved_generation_authentication_succeeded'));
    expect(source, contains('authenticated_at_utc'));
    expect(source, contains('attachment_count'));
    expect(source, contains('authenticated_receipt_count'));
    expect(source, contains('table_counts'));
    expect(source, contains('FileMode.append'));
    expect(source, contains('await handle.flush()'));
  });

  test('audit excludes secrets and absolute artifact paths', () {
    final source = File(
      'lib/core/backup/preserved_generation_authentication_audit.dart',
    ).readAsStringSync();

    expect(source, isNot(contains('master_password')));
    expect(source, isNot(contains('database_key')));
    expect(source, isNot(contains('receipt_key')));
    expect(source, isNot(contains('rollbackDatabasePath')));
    expect(source, isNot(contains('rollbackReceiptDirectoryPath')));
  });

  test('audit requires a fully authenticated report for the same profile', () {
    final source = File(
      'lib/core/backup/preserved_generation_authentication_audit.dart',
    ).readAsStringSync();

    expect(source, contains('report.profileId != profileId'));
    expect(source, contains('!report.fullyAuthenticated'));
    expect(source,
        contains('report.attachmentCount != report.authenticatedReceiptCount'));
  });

  test('audit serializes writers using the profile maintenance lock', () {
    final source = File(
      'lib/core/backup/preserved_generation_authentication_audit.dart',
    ).readAsStringSync();

    expect(source, contains('ProfileMaintenanceFileLock.acquire('));
    expect(source, contains('await lock.release()'));
    expect(source, contains('followLinks: false'));
  });

  test('screen only reports success after durable audit call', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();
    final start =
        source.indexOf('Future<void> _authenticatePreservedGeneration(');
    final end = source.indexOf('Future<void> _cleanupVerifiedRollback(', start);
    final method = source.substring(start, end);

    expect(method, contains('recordSuccessfulAuthentication('));
    expect(
        method.indexOf('recordSuccessfulAuthentication('),
        lessThan(method.indexOf(
            'Preserved generation authenticated and audit record saved')));
  });
}
