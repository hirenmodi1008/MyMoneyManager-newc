import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:my_money_manager/core/backup/backup_payload_archive.dart';
import 'package:my_money_manager/core/backup/backup_restore_stager.dart';
import 'package:my_money_manager/core/backup/password_protected_backup_service.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  late Directory temp;
  late BackupPayloadArchive archive;
  late PasswordProtectedBackupService backupService;
  late BackupRestoreStager stager;

  final profile = ProfileId('profile-round-trip');
  const password = 'round trip backup password 2026';
  final sourceEntries = <String, List<int>>{
    'profile_manifest.json': utf8.encode(jsonEncode({
      'v': 1,
      'profile_id': 'profile-round-trip',
      'database_entry': 'profile.db',
    })),
    'profile.db': List<int>.generate(257, (index) => (index * 13) & 0xff),
    'private_receipts/receipt-001.enc': [0, 1, 2, 3, 250, 251, 252, 253],
    'keys/receipt-key.envelope': [31, 41, 59, 26, 53, 58],
    'recovery/profile-recovery.envelope': [97, 93, 23, 84, 62],
  };

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('mmm-backup-round-trip-');
    archive = BackupPayloadArchive();
    backupService = PasswordProtectedBackupService();
    stager = BackupRestoreStager(archive: archive);
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test(
      'password-protected export restores every supplied archive entry byte-for-byte',
      () async {
    final encodedArchive = archive.encode(sourceEntries);
    final protectedBackup = await backupService.seal(
      profileId: profile,
      password: password,
      payload: encodedArchive,
    );

    final authenticatedPayload = await backupService.open(
      backup: protectedBackup,
      expectedProfileId: profile,
      password: password,
    );
    final stage = await stager.stage(
      authenticatedPayload: authenticatedPayload,
      expectedProfileId: profile,
      stagingRoot: temp,
    );

    final restoredNames = <String>{};
    for (final entry in sourceEntries.entries) {
      final restoredFile = File('${stage.path}/${entry.key}');
      expect(await restoredFile.exists(), isTrue, reason: entry.key);
      expect(
        await restoredFile.readAsBytes(),
        entry.value,
        reason: 'Restored bytes differ for ${entry.key}',
      );
      restoredNames.add(entry.key);
    }

    final actualFiles = await stage
        .list(recursive: true, followLinks: false)
        .where((entity) => entity is File)
        .cast<File>()
        .toList();
    final actualRelativeNames = actualFiles
        .map((file) =>
            p.relative(file.path, from: stage.path).replaceAll(r'\\', '/'))
        .toSet();

    expect(actualRelativeNames, restoredNames);
    expect(actualRelativeNames.length, sourceEntries.length);
  });

  test('wrong password cannot produce a staged restore directory', () async {
    final protectedBackup = await backupService.seal(
      profileId: profile,
      password: password,
      payload: archive.encode(sourceEntries),
    );

    await expectLater(
      backupService.open(
        backup: protectedBackup,
        expectedProfileId: profile,
        password: 'a different backup password 2026',
      ),
      throwsA(isA<StateError>()),
    );

    expect(
      await Directory('${temp.path}/restore_${profile.value}.stage').exists(),
      isFalse,
    );
  });

  test('profile-bound backup cannot be restored into another profile stage',
      () async {
    final protectedBackup = await backupService.seal(
      profileId: profile,
      password: password,
      payload: archive.encode(sourceEntries),
    );

    await expectLater(
      backupService.open(
        backup: protectedBackup,
        expectedProfileId: ProfileId('different-profile'),
        password: password,
      ),
      throwsA(isA<StateError>()),
    );

    expect(
      await Directory('${temp.path}/restore_different-profile.stage').exists(),
      isFalse,
    );
  });

  test(
      'authenticated payload with a damaged archive is rejected before staging',
      () async {
    final malformedArchive = archive.encode(sourceEntries).sublist(0, 20);
    final protectedBackup = await backupService.seal(
      profileId: profile,
      password: password,
      payload: malformedArchive,
    );
    final authenticatedPayload = await backupService.open(
      backup: protectedBackup,
      expectedProfileId: profile,
      password: password,
    );

    await expectLater(
      stager.stage(
        authenticatedPayload: authenticatedPayload,
        expectedProfileId: profile,
        stagingRoot: temp,
      ),
      throwsFormatException,
    );

    expect(
      await Directory('${temp.path}/restore_${profile.value}.stage').exists(),
      isFalse,
    );
  });
}
