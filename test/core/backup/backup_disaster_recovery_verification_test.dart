import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_payload_archive.dart';
import 'package:my_money_manager/core/backup/backup_restore_stager.dart';
import 'package:my_money_manager/core/backup/encrypted_backup_container.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  late Directory temp;
  late BackupPayloadArchive archive;
  late EncryptedBackupContainer container;
  late BackupRestoreStager stager;
  final profile = ProfileId('profile-disaster-recovery');
  final backupKey = List<int>.generate(32, (index) => index + 1);

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('mmm-disaster-recovery-');
    archive = BackupPayloadArchive();
    container = EncryptedBackupContainer();
    stager = BackupRestoreStager(archive: archive);
  });

  tearDown(() async {
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  });

  List<int> payload({
    String? profileId,
    String databaseEntry = 'profile.db',
  }) {
    return archive.encode({
      'profile_manifest.json': utf8.encode(jsonEncode({
        'v': 1,
        'profile_id': profileId ?? profile.value,
        'database_entry': databaseEntry,
      })),
      'profile.db': [11, 22, 33, 44],
      'receipts/receipt-a.enc': [55, 66, 77],
    });
  }

  test('encrypted backup opens and stages all expected profile files',
      () async {
    final assembled = payload();
    final sealed = await container.seal(
      profileId: profile,
      backupKey: backupKey,
      payload: assembled,
    );
    final authenticated = await container.open(
      container: sealed,
      expectedProfileId: profile,
      backupKey: backupKey,
    );
    final stage = await stager.stage(
      authenticatedPayload: authenticated,
      expectedProfileId: profile,
      stagingRoot: temp,
    );

    expect(
        await File('${stage.path}/profile.db').readAsBytes(), [11, 22, 33, 44]);
    expect(
      await File('${stage.path}/receipts/receipt-a.enc').readAsBytes(),
      [55, 66, 77],
    );
  });

  test('tampered encrypted backup is rejected before staging', () async {
    final sealed = await container.seal(
      profileId: profile,
      backupKey: backupKey,
      payload: payload(),
    );
    final tampered = List<int>.from(sealed);
    tampered[tampered.length - 1] ^= 0x80;

    await expectLater(
      container.open(
        container: tampered,
        expectedProfileId: profile,
        backupKey: backupKey,
      ),
      throwsStateError,
    );
    expect(
      await Directory('${temp.path}/restore_${profile.value}.stage').exists(),
      isFalse,
    );
  });

  test('backup for another profile is rejected before staging', () async {
    final sealed = await container.seal(
      profileId: ProfileId('different-profile'),
      backupKey: backupKey,
      payload: payload(profileId: 'different-profile'),
    );

    await expectLater(
      container.open(
        container: sealed,
        expectedProfileId: profile,
        backupKey: backupKey,
      ),
      throwsStateError,
    );
    expect(
      await Directory('${temp.path}/restore_${profile.value}.stage').exists(),
      isFalse,
    );
  });

  test('staging failure after a partial write removes the stage directory',
      () async {
    final conflictingPayload = archive.encode({
      'profile_manifest.json': utf8.encode(jsonEncode({
        'v': 1,
        'profile_id': profile.value,
        'database_entry': 'profile.db',
      })),
      'profile.db': [1, 2, 3],
      'receipts': [4, 5, 6],
      'receipts/child.enc': [7, 8, 9],
    });

    await expectLater(
      stager.stage(
        authenticatedPayload: conflictingPayload,
        expectedProfileId: profile,
        stagingRoot: temp,
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(
      await Directory('${temp.path}/restore_${profile.value}.stage').exists(),
      isFalse,
    );
  });

  test('repeated exports use distinct nonces and remain independently readable',
      () async {
    final first = await container.seal(
      profileId: profile,
      backupKey: backupKey,
      payload: payload(),
    );
    final second = await container.seal(
      profileId: profile,
      backupKey: backupKey,
      payload: payload(),
    );
    final nonceStart = 7 + utf8.encode(profile.value).length;

    expect(
      first.sublist(nonceStart, nonceStart + 12),
      isNot(second.sublist(nonceStart, nonceStart + 12)),
    );
    expect(
      await container.open(
        container: first,
        expectedProfileId: profile,
        backupKey: backupKey,
      ),
      payload(),
    );
    expect(
      await container.open(
        container: second,
        expectedProfileId: profile,
        backupKey: backupKey,
      ),
      payload(),
    );
  });
}
