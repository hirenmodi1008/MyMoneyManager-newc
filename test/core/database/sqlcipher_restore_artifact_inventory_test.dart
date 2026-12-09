import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/sqlcipher_profile_database_factory.dart';

void main() {
  group('SQLCipher restore artifact inventory', () {
    late Directory temporary;

    setUp(() async {
      temporary = await Directory.systemTemp.createTemp(
        'mmm-restore-artifact-inventory-',
      );
    });

    tearDown(() async {
      if (await temporary.exists()) {
        await temporary.delete(recursive: true);
      }
    });

    test('finds stage, rollback and SQLite sidecar files by profile', () async {
      const firstProfile = 'profile-a';
      const secondProfile = 'profile-b';
      final names = [
        'p_$firstProfile.db.restore-stage',
        'p_$firstProfile.db.restore-stage-wal',
        'p_$firstProfile.db.restore-rollback',
        'p_$secondProfile.db.restore-rollback-shm',
        'p_unrelated.db',
        'notes.restore-stage',
      ];
      for (final name in names) {
        await File('${temporary.path}/$name').writeAsString('artifact');
      }

      final result =
          await SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreArtifactsInDirectory(
        temporary,
      );

      expect(result.map((item) => item.profileId.value).toList(), [
        firstProfile,
        secondProfile,
      ]);
      expect(result.first.artifactNames, [
        'p_$firstProfile.db.restore-rollback',
        'p_$firstProfile.db.restore-stage',
        'p_$firstProfile.db.restore-stage-wal',
      ]);
      expect(result.last.artifactNames, [
        'p_$secondProfile.db.restore-rollback-shm',
      ]);
    });

    test('discovers unknown restore-shaped suffixes for manual review', () async {
      const name = 'p_profile-unknown.db.restore-stage-extra';
      await File('${temporary.path}/$name').writeAsString('unknown artifact');

      final result =
          await SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreArtifactsInDirectory(
        temporary,
      );

      expect(result, hasLength(1));
      expect(result.single.profileId.value, 'profile-unknown');
      expect(result.single.artifactNames, [name]);
    });

    test('includes a matching symlink without following its target', () async {
      final outside = await File('${temporary.parent.path}/mmm-outside-artifact');
      await outside.writeAsString('do not read');
      addTearDown(() async {
        if (await outside.exists()) await outside.delete();
      });
      final link = Link(
        '${temporary.path}/p_profile-link.db.restore-stage',
      );
      await link.create(outside.path);

      final result =
          await SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreArtifactsInDirectory(
        temporary,
      );

      expect(result, hasLength(1));
      expect(result.single.profileId.value, 'profile-link');
      expect(result.single.artifactNames, [
        'p_profile-link.db.restore-stage',
      ]);
    });

    test('returns no artifacts for a missing database directory', () async {
      final missing = Directory('${temporary.path}/missing');
      final result =
          await SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreArtifactsInDirectory(
        missing,
      );
      expect(result, isEmpty);
    });

    test('rejects a database root that is a file', () async {
      final file = File('${temporary.path}/not-a-directory');
      await file.writeAsString('not a directory');

      await expectLater(
        SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreArtifactsInDirectory(
          Directory(file.path),
        ),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}
