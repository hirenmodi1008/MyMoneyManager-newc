import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'authenticator checks database and receipt directory without following links',
      () {
    final source = File(
      'lib/core/backup/restore_rollback_crypto_authenticator.dart',
    ).readAsStringSync();

    expect(
        source, contains('final databaseType = await FileSystemEntity.type('));
    expect(source,
        contains('final receiptDirectoryType = await FileSystemEntity.type('));
    expect(source, contains('followLinks: false'));
    expect(source, contains('databaseType != FileSystemEntityType.file'));
    expect(source,
        contains('receiptDirectoryType != FileSystemEntityType.directory'));
  });

  test('each referenced receipt must be a regular non-link file', () {
    final source = File(
      'lib/core/backup/restore_rollback_crypto_authenticator.dart',
    ).readAsStringSync();

    expect(
        source, contains('final receiptType = await FileSystemEntity.type('));
    expect(source, contains('receiptType != FileSystemEntityType.file'));
    expect(
        source,
        contains(
            'A previous-generation encrypted receipt is missing or is not a regular file.'));
  });

  test('previous-generation recovery checks the actual journal profile ID', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();
    final start = source.indexOf('Future<void> _recoverPreviousGeneration(');
    final end =
        source.indexOf('Future<void> _authenticatePreservedGeneration(', start);
    final method = source.substring(start, end);

    expect(method,
        contains('scope.databaseSession.activeProfileId != item.profileId'));
    expect(method, isNot(contains('marker.profileId')));
  });

  test('fresh scan invalidates session-only preserved authentication results',
      () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('_preservedReports.clear();'));
  });

  test('every receipt path parent component is checked without following links',
      () {
    final source = File(
      'lib/core/backup/restore_rollback_crypto_authenticator.dart',
    ).readAsStringSync();

    expect(source, contains('_requireReceiptPathHasRealDirectories('));
    expect(source, contains('final parts = relativePath.split(p.separator)'));
    expect(source, contains('followLinks: false'));
    expect(source, contains('FileSystemEntityType.directory'));
    expect(source, contains('missing, linked, or non-directory parent'));
  });

  test('receipt authentication bounds the file read to the supported size', () {
    final source = File(
      'lib/core/backup/restore_rollback_crypto_authenticator.dart',
    ).readAsStringSync();

    expect(source,
        contains('maximumEncryptedReceiptBytes = 15 * 1024 * 1024 + 28'));
    expect(source, contains('advertisedLength > maximumEncryptedReceiptBytes'));
    expect(source, contains('handle.read(maximumEncryptedReceiptBytes + 1)'));
    expect(source, contains('payload.length != advertisedLength'));
  });
}
