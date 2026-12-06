import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_restore_crash_recovery.dart';
import 'package:my_money_manager/core/database/sqlcipher_profile_database_factory.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

class _FakeDatabaseFactory extends SqlCipherProfileDatabaseFactory {
  @override
  Future<bool> databaseFileExists(ProfileId profileId) async => true;
}

void main() {
  late Directory root;
  late Directory stage;
  late Directory documents;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mmm-restore-journal-');
    stage = Directory('${root.path}/restore_profile-a.stage');
    documents = Directory('${root.path}/documents');
    await stage.create();
    await documents.create();
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test(
      'startup recovery discovers top-level journal and profile-scoped rollback',
      () async {
    final profileId = ProfileId('profile-a');
    final rollbackDb = File('${root.path}/previous_profile_profile-a.db');
    await rollbackDb.writeAsBytes([1, 2, 3]);
    final rollbackReceipts = Directory(
      '${documents.path}/private_receipts/profile-a.restore-123.rollback',
    );
    await rollbackReceipts.create(recursive: true);

    final journal = File('${root.path}/restore_commit_profile-a.json');
    await journal.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': profileId.value,
      'phase': 'new_receipts_installed',
      'had_database': true,
      'rollback_database_path': rollbackDb.path,
      'rollback_receipts_path': rollbackReceipts.path,
    }));

    final items = await BackupRestoreCrashRecovery(
      databaseFactory: _FakeDatabaseFactory(),
    ).inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items, hasLength(1));
    expect(
        items.single.status, RestoreRecoveryStatus.journalNeedsManualRecovery);
    expect(items.single.profileId, profileId);
    expect(items.single.databaseRollbackExists, isTrue);
    expect(items.single.receiptRollbackExists, isTrue);
  });

  test(
      'empty rollback receipt directory represents a profile with no prior receipts',
      () async {
    final rollbackReceipts = Directory(
      '${documents.path}/private_receipts/profile-a.restore-456.rollback',
    );
    await rollbackReceipts.create(recursive: true);
    final journal = File('${root.path}/restore_commit_profile-a.json');
    await journal.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-a',
      'phase': 'old_receipts_preserved',
      'had_database': false,
      'rollback_database_path': '${root.path}/previous_profile_profile-a.db',
      'rollback_receipts_path': rollbackReceipts.path,
    }));

    final items = await BackupRestoreCrashRecovery(
      databaseFactory: _FakeDatabaseFactory(),
    ).inspect(stagingRoot: root, documentsDirectory: documents);

    expect(items, hasLength(1));
    expect(
        items.single.status, RestoreRecoveryStatus.journalNeedsManualRecovery);
    expect(items.single.receiptRollbackExists, isTrue);
    expect(items.single.hadDatabase, isFalse);
  });

  test('journal pointing to another profile rollback file is rejected',
      () async {
    final rollbackDb = File('${root.path}/previous_profile_profile-b.db');
    await rollbackDb.writeAsBytes([1, 2, 3]);
    final rollbackReceipts = Directory(
      '${documents.path}/private_receipts/profile-a.restore-123.rollback',
    );
    await rollbackReceipts.create(recursive: true);
    final journal = File('${root.path}/restore_commit_profile-a.json');
    await journal.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-a',
      'phase': 'prepared',
      'had_database': true,
      'rollback_database_path': rollbackDb.path,
      'rollback_receipts_path': rollbackReceipts.path,
    }));

    final items = await BackupRestoreCrashRecovery(
      databaseFactory: _FakeDatabaseFactory(),
    ).inspect(
      stagingRoot: root,
      documentsDirectory: documents,
    );

    expect(items, hasLength(1));
    expect(items.single.status, RestoreRecoveryStatus.journalInvalid);
  });

  test('journal-shaped symbolic link is surfaced as invalid instead of skipped',
      () async {
    final target = File('${root.path}/journal-target.json');
    await target.writeAsString('{}');
    final link = Link('${root.path}/restore_commit_profile-a.json');
    try {
      await link.create(target.path);
    } on FileSystemException {
      return;
    }

    final items = await BackupRestoreCrashRecovery(
      databaseFactory: _FakeDatabaseFactory(),
    ).inspect(stagingRoot: root, documentsDirectory: documents);

    expect(items, hasLength(1));
    expect(items.single.status, RestoreRecoveryStatus.journalInvalid);
    expect(items.single.journalPath, link.path);
    expect(items.single.explanation, contains('regular file'));
  });

  test('oversized restore journal is rejected before JSON parsing', () async {
    final journal = File('${root.path}/restore_commit_profile-a.json');
    await journal.writeAsString(
      '{"v":1,"profile_id":"profile-a","padding":"'
      '${List<String>.filled(64 * 1024, 'x').join()}"}',
    );

    final items = await BackupRestoreCrashRecovery(
      databaseFactory: _FakeDatabaseFactory(),
    ).inspect(stagingRoot: root, documentsDirectory: documents);

    expect(items, hasLength(1));
    expect(items.single.status, RestoreRecoveryStatus.journalInvalid);
    expect(items.single.explanation, contains('64 KiB'));
  });

  test('invalid UTF-8 restore journal is reported as invalid', () async {
    final journal = File('${root.path}/restore_commit_profile-a.json');
    await journal.writeAsBytes([0xff, 0xfe, 0xfd]);

    final items = await BackupRestoreCrashRecovery(
      databaseFactory: _FakeDatabaseFactory(),
    ).inspect(stagingRoot: root, documentsDirectory: documents);

    expect(items, hasLength(1));
    expect(items.single.status, RestoreRecoveryStatus.journalInvalid);
    expect(items.single.rollbackDatabasePath, isNull);
  });

  test('journal-shaped directory is surfaced as invalid instead of ignored',
      () async {
    final journalDirectory = Directory(
      '${root.path}/restore_commit_profile-a.json',
    );
    await journalDirectory.create();

    final items = await BackupRestoreCrashRecovery(
      databaseFactory: _FakeDatabaseFactory(),
    ).inspect(stagingRoot: root, documentsDirectory: documents);

    expect(items, hasLength(1));
    expect(items.single.status, RestoreRecoveryStatus.journalInvalid);
    expect(items.single.explanation, contains('regular file'));
  });

  test('journal rejects profile ID containing path punctuation', () async {
    final journal = File('${root.path}/restore_commit_profile-a!.json');
    await journal.writeAsString(jsonEncode({
      'v': 1,
      'profile_id': 'profile-a!',
      'phase': 'prepared',
      'had_database': true,
      'rollback_database_path': '${root.path}/previous_profile_profile-a!.db',
      'rollback_receipts_path':
          '${documents.path}/private_receipts/profile-a!.restore-123.rollback',
    }));

    final items = await BackupRestoreCrashRecovery(
      databaseFactory: _FakeDatabaseFactory(),
    ).inspect(stagingRoot: root, documentsDirectory: documents);

    expect(items, hasLength(1));
    expect(items.single.status, RestoreRecoveryStatus.journalInvalid);
    expect(items.single.profileId.value, 'unknown');
    expect(items.single.rollbackDatabasePath, isNull);
    expect(items.single.explanation, contains('unsafe characters'));
  });

  test('journal rejects empty or overlong profile identifiers', () async {
    final invalidIds = <String>[
      '',
      List<String>.filled(129, 'a').join(),
    ];

    for (final invalidId in invalidIds) {
      final filenameId = invalidId.isEmpty ? 'empty' : 'long';
      final journal = File('${root.path}/restore_commit_$filenameId.json');
      await journal.writeAsString(jsonEncode({
        'v': 1,
        'profile_id': invalidId,
        'phase': 'prepared',
        'had_database': false,
        'rollback_database_path': '${root.path}/previous_profile_$invalidId.db',
        'rollback_receipts_path':
            '${documents.path}/private_receipts/$invalidId.restore-123.rollback',
      }));

      final items = await BackupRestoreCrashRecovery(
        databaseFactory: _FakeDatabaseFactory(),
      ).inspect(stagingRoot: root, documentsDirectory: documents);

      expect(items, hasLength(1));
      expect(items.single.status, RestoreRecoveryStatus.journalInvalid);
      expect(items.single.profileId.value, 'unknown');
      await journal.delete();
    }
  });

  test('rejects a symbolic link used as the staging root', () async {
    final actualRoot = Directory('${root.path}/actual-staging');
    await actualRoot.create();
    final linkedRoot = Directory('${root.path}/linked-staging');
    try {
      await Link(linkedRoot.path).create(actualRoot.path);
    } on FileSystemException {
      return;
    }

    await expectLater(
      BackupRestoreCrashRecovery(
        databaseFactory: _FakeDatabaseFactory(),
      ).inspect(
        stagingRoot: linkedRoot,
        documentsDirectory: documents,
      ),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('rejects a regular file used as the staging root', () async {
    final fileRoot = File('${root.path}/staging-file');
    await fileRoot.writeAsString('not a directory');

    await expectLater(
      BackupRestoreCrashRecovery(
        databaseFactory: _FakeDatabaseFactory(),
      ).inspect(
        stagingRoot: Directory(fileRoot.path),
        documentsDirectory: documents,
      ),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('rejects a symbolic link used as the documents directory', () async {
    final actualDocuments = Directory('${root.path}/actual-documents');
    await actualDocuments.create();
    final linkedDocuments = Directory('${root.path}/linked-documents');
    try {
      await Link(linkedDocuments.path).create(actualDocuments.path);
    } on FileSystemException {
      return;
    }

    await expectLater(
      BackupRestoreCrashRecovery(
        databaseFactory: _FakeDatabaseFactory(),
      ).inspect(
        stagingRoot: root,
        documentsDirectory: linkedDocuments,
      ),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('returns multiple recovery journals in stable path order', () async {
    for (final id in ['profile-z', 'profile-a']) {
      final rollbackReceipts = Directory(
        '${documents.path}/private_receipts/$id.restore-token.rollback',
      );
      await rollbackReceipts.create(recursive: true);
      final journal = File('${root.path}/restore_commit_$id.json');
      await journal.writeAsString(jsonEncode({
        'v': 1,
        'profile_id': id,
        'phase': 'prepared',
        'had_database': false,
        'rollback_database_path': '${root.path}/previous_profile_$id.db',
        'rollback_receipts_path': rollbackReceipts.path,
      }));
    }

    final items = await BackupRestoreCrashRecovery(
      databaseFactory: _FakeDatabaseFactory(),
    ).inspect(stagingRoot: root, documentsDirectory: documents);

    expect(items, hasLength(2));
    expect(
      items.map((item) => item.journalPath).toList(),
      [
        '${root.path}/restore_commit_profile-a.json',
        '${root.path}/restore_commit_profile-z.json',
      ],
    );
  });
}
