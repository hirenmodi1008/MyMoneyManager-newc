import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/database/sqlcipher_profile_database_factory.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  group('SQLCipher restore artifact layout inspection', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('mmm-restore-layout-');
    });

    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    Future<RestoreDatabaseArtifactLayoutSnapshot> inspect() =>
        SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreLayoutInDirectory(
          root,
          const ProfileId('layout-test'),
        );

    Future<void> add(String name) async {
      await File('${root.path}/$name').writeAsString('opaque fixture');
    }

    const target = 'p_layout-test.db';
    const stage = '$target.restore-stage';
    const rollback = '$target.restore-rollback';


    test('global inventory lists restore artifacts for their profile', () async {
      await add(stage);
      await add('$stage-wal');
      await add(rollback);
      final artifacts =
          await SqlCipherProfileDatabaseFactory
              .inspectSqlCipherRestoreArtifactsInDirectory(root);
      expect(artifacts, hasLength(1));
      expect(artifacts.single.profileId, const ProfileId('layout-test'));
      expect(
        artifacts.single.artifactNames,
        containsAll([stage, '$stage-wal', rollback]),
      );
    });

    test('clean target has no interrupted restore layout', () async {
      await add(target);
      final result = await inspect();
      expect(result.layout, RestoreDatabaseArtifactLayout.clean);
      expect(result.targetPresent, isTrue);
      expect(result.requiresManualReview, isFalse);
    });

    test('stage beside target is classified without assuming validity', () async {
      await add(target);
      await add(stage);
      final result = await inspect();
      expect(result.layout, RestoreDatabaseArtifactLayout.targetAndStage);
      expect(result.requiresManualReview, isTrue);
    });

    test('rollback beside target is classified for authenticated review', () async {
      await add(target);
      await add(rollback);
      final result = await inspect();
      expect(result.layout, RestoreDatabaseArtifactLayout.targetAndRollback);
    });

    test('stage and rollback with target are ambiguous to automatic recovery', () async {
      await add(target);
      await add(stage);
      await add(rollback);
      final result = await inspect();
      expect(
        result.layout,
        RestoreDatabaseArtifactLayout.targetAndStageAndRollback,
      );
    });

    test('missing target with stage and rollback is explicitly identified', () async {
      await add(stage);
      await add(rollback);
      final result = await inspect();
      expect(
        result.layout,
        RestoreDatabaseArtifactLayout.targetMissingWithStageAndRollback,
      );
      expect(result.targetPresent, isFalse);
    });

    test('missing target with only stage is explicitly identified', () async {
      await add(stage);
      final result = await inspect();
      expect(result.layout, RestoreDatabaseArtifactLayout.targetMissingWithStage);
    });

    test('missing target with only rollback is explicitly identified', () async {
      await add(rollback);
      final result = await inspect();
      expect(
        result.layout,
        RestoreDatabaseArtifactLayout.targetMissingWithRollback,
      );
    });

    test('sidecars without main files are classified separately', () async {
      await add('$stage-wal');
      await add('$rollback-shm');
      final result = await inspect();
      expect(result.layout, RestoreDatabaseArtifactLayout.sidecarsOnly);
      expect(result.stageSidecars, ['$stage-wal']);
      expect(result.rollbackSidecars, ['$rollback-shm']);
    });

    test('sidecars accompanying stage remain visible in snapshot', () async {
      await add(target);
      await add(stage);
      await add('$stage-wal');
      await add('$stage-journal');
      final result = await inspect();
      expect(result.layout, RestoreDatabaseArtifactLayout.targetAndStage);
      expect(result.stageSidecars, ['$stage-journal', '$stage-wal']);
    });

    test('unrecognized restore-shaped entries are ambiguous', () async {
      await add('$target.restore-stage-extra');
      final result = await inspect();
      expect(result.layout, RestoreDatabaseArtifactLayout.ambiguous);
      expect(result.unrecognizedNames, ['$target.restore-stage-extra']);
    });

    test('matching symlink is classified ambiguous without following it', () async {
      final outside = await File('${root.parent.path}/mmm-layout-outside');
      await outside.writeAsString('do not read');
      addTearDown(() async {
        if (await outside.exists()) await outside.delete();
      });
      await Link('${root.path}/$stage').create(outside.path);
      final result = await inspect();
      expect(result.layout, RestoreDatabaseArtifactLayout.ambiguous);
      expect(result.nonRegularNames, [stage]);
      expect(await outside.readAsString(), 'do not read');
    });

    test('a missing database directory is a clean empty layout', () async {
      final missing = Directory('${root.path}/missing');
      final result =
          await SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreLayoutInDirectory(
        missing,
        const ProfileId('layout-test'),
      );
      expect(result.layout, RestoreDatabaseArtifactLayout.clean);
    });

    test('a file cannot be used as the database directory', () async {
      final directory = Directory('${root.path}/not-a-directory');
      await File(directory.path).writeAsString('not a directory');
      await expectLater(
        SqlCipherProfileDatabaseFactory.inspectSqlCipherRestoreLayoutInDirectory(
          directory,
          const ProfileId('layout-test'),
        ),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}
