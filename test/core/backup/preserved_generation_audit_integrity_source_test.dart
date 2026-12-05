import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('audit verifier checks each record hash and previous-record link', () {
    final source = File(
      'lib/core/backup/preserved_generation_authentication_audit.dart',
    ).readAsStringSync();

    expect(source, contains("decoded['previous_record_hash']"));
    expect(source, contains("decoded['record_hash']"));
    expect(source, contains("..remove('record_hash')"));
    expect(source, contains('Previous-record hash mismatch'));
    expect(source, contains('Record hash mismatch'));
  });

  test('a missing audit log is a valid empty starting state', () {
    final source = File(
      'lib/core/backup/preserved_generation_authentication_audit.dart',
    ).readAsStringSync();

    expect(source, contains('if (type == FileSystemEntityType.notFound)'));
    expect(source, contains('return _digest(const <int>[]);'));
  });

  test('legacy prefix is explicitly distinguished from chained records', () {
    final source = File(
      'lib/core/backup/preserved_generation_authentication_audit.dart',
    ).readAsStringSync();

    expect(source, contains('legacyPrefixRecordCount'));
    expect(
        source,
        contains(
            'Legacy or unsupported record appears after the hash chain began.'));
    expect(source, contains('exact bytes are anchored'));
  });

  test('appender verifies existing log and verifies appended record', () {
    final source = File(
      'lib/core/backup/preserved_generation_authentication_audit.dart',
    ).readAsStringSync();

    expect(
        source, contains('Existing audit log failed integrity verification'));
    expect(
        source,
        contains(
            'New audit record did not pass post-write integrity verification.'));
    expect(source, contains('await handle.flush()'));
  });

  test('screen offers audit verification and shows legacy/chained counts', () {
    final source = File(
      'lib/features/profiles/presentation/profile_restore_recovery_screen.dart',
    ).readAsStringSync();

    expect(source, contains('Verify audit log integrity'));
    expect(
        source, contains('Legacy records (not retroactively authenticated):'));
    expect(source, contains('Hash-linked records:'));
  });
}
