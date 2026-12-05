import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_payload_archive.dart';
import 'package:my_money_manager/core/backup/backup_restore_stager.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  late Directory temp;
  late BackupRestoreStager stager;
  final profile = ProfileId('profile-abc');

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('mmm-stage-test-');
    stager = BackupRestoreStager();
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  List<int> payloadFor(String profileId) {
    return BackupPayloadArchive().encode({
      'profile_manifest.json': utf8.encode(jsonEncode({
        'v': 1,
        'profile_id': profileId,
        'database_entry': 'profile.db',
      })),
      'profile.db': [1, 2, 3, 4],
      'receipts/a.enc': [9, 8, 7],
    });
  }

  test('stages validated profile database and receipt files', () async {
    final stage = await stager.stage(
      authenticatedPayload: payloadFor(profile.value),
      expectedProfileId: profile,
      stagingRoot: temp,
    );
    expect(await File('${stage.path}/profile.db').readAsBytes(), [1, 2, 3, 4]);
    expect(await File('${stage.path}/receipts/a.enc').readAsBytes(), [9, 8, 7]);
  });

  test('rejects another profile before creating staging directory', () async {
    await expectLater(
      stager.stage(
        authenticatedPayload: payloadFor('other-profile'),
        expectedProfileId: profile,
        stagingRoot: temp,
      ),
      throwsStateError,
    );
    expect(
        await Directory('${temp.path}/restore_${profile.value}.stage').exists(),
        isFalse);
  });

  test('rejects missing manifest and database', () async {
    final bad = BackupPayloadArchive().encode({
      'other.txt': [1]
    });
    await expectLater(
      stager.stage(
        authenticatedPayload: bad,
        expectedProfileId: profile,
        stagingRoot: temp,
      ),
      throwsFormatException,
    );
  });

  test('does not overwrite an existing staging directory', () async {
    final existing = Directory('${temp.path}/restore_${profile.value}.stage');
    await existing.create(recursive: true);
    await expectLater(
      stager.stage(
        authenticatedPayload: payloadFor(profile.value),
        expectedProfileId: profile,
        stagingRoot: temp,
      ),
      throwsStateError,
    );
  });
}
