import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/encrypted_backup_container.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  late EncryptedBackupContainer codec;
  final profile = ProfileId('profile-123');
  final key = List<int>.generate(32, (i) => i + 1);
  final payload = List<int>.generate(1024, (i) => i % 251);

  setUp(() {
    codec = EncryptedBackupContainer();
  });

  test('round trips encrypted payload for the same profile', () async {
    final sealed = await codec.seal(
      profileId: profile,
      backupKey: key,
      payload: payload,
    );
    expect(_containsSubsequence(sealed, payload), isFalse);
    final opened = await codec.open(
      container: sealed,
      expectedProfileId: profile,
      backupKey: key,
    );
    expect(opened, payload);
  });

  test('rejects a wrong key and modified ciphertext', () async {
    final sealed = await codec.seal(
      profileId: profile,
      backupKey: key,
      payload: payload,
    );
    await expectLater(
      codec.open(
        container: sealed,
        expectedProfileId: profile,
        backupKey: List<int>.filled(32, 99),
      ),
      throwsStateError,
    );
    final modified = List<int>.from(sealed);
    modified[modified.length - 1] ^= 0x01;
    await expectLater(
      codec.open(
        container: modified,
        expectedProfileId: profile,
        backupKey: key,
      ),
      throwsStateError,
    );
  });

  test('rejects cross-profile restore and unsupported version', () async {
    final sealed = await codec.seal(
      profileId: profile,
      backupKey: key,
      payload: payload,
    );
    await expectLater(
      codec.open(
        container: sealed,
        expectedProfileId: ProfileId('other-profile'),
        backupKey: key,
      ),
      throwsStateError,
    );
    final badVersion = List<int>.from(sealed)..[4] = 99;
    await expectLater(
      codec.open(
        container: badVersion,
        expectedProfileId: profile,
        backupKey: key,
      ),
      throwsFormatException,
    );
  });

  test('rejects truncated data and invalid key length', () async {
    await expectLater(
      codec.open(
        container: [1, 2, 3],
        expectedProfileId: profile,
        backupKey: key,
      ),
      throwsFormatException,
    );
    await expectLater(
      codec.seal(
        profileId: profile,
        backupKey: [1, 2],
        payload: payload,
      ),
      throwsArgumentError,
    );
  });
}


bool _containsSubsequence(List<int> source, List<int> target) {
  if (target.isEmpty || target.length > source.length) return false;
  for (var start = 0; start <= source.length - target.length; start++) {
    var matches = true;
    for (var offset = 0; offset < target.length; offset++) {
      if (source[start + offset] != target[offset]) {
        matches = false;
        break;
      }
    }
    if (matches) return true;
  }
  return false;
}
