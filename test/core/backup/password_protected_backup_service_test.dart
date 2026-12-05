import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/password_protected_backup_service.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  group('PasswordProtectedBackupService', () {
    late PasswordProtectedBackupService service;
    final profile = ProfileId('profile-password-backup');
    final payload = List<int>.generate(128, (index) => (index * 7) & 0xff);
    const password = 'correct horse battery staple 2026';

    setUp(() {
      service = PasswordProtectedBackupService();
    });

    test('seals and opens a backup with the same password and profile',
        () async {
      final backup = await service.seal(
        profileId: profile,
        password: password,
        payload: payload,
      );

      final clear = await service.open(
        backup: backup,
        expectedProfileId: profile,
        password: password,
      );

      expect(clear, Uint8List.fromList(payload));
    });

    test('uses a fresh salt for independently created backups', () async {
      final first = await service.seal(
        profileId: profile,
        password: password,
        payload: payload,
      );
      final second = await service.seal(
        profileId: profile,
        password: password,
        payload: payload,
      );

      expect(first.sublist(9, 25), isNot(second.sublist(9, 25)));
    });

    test('rejects a wrong password without returning plaintext', () async {
      final backup = await service.seal(
        profileId: profile,
        password: password,
        payload: payload,
      );

      await expectLater(
        service.open(
          backup: backup,
          expectedProfileId: profile,
          password: 'a completely different password',
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects profile substitution', () async {
      final backup = await service.seal(
        profileId: profile,
        password: password,
        payload: payload,
      );

      await expectLater(
        service.open(
          backup: backup,
          expectedProfileId: ProfileId('another-profile'),
          password: password,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects modified KDF salt', () async {
      final backup = await service.seal(
        profileId: profile,
        password: password,
        payload: payload,
      );
      backup[9] ^= 0x80;

      await expectLater(
        service.open(
          backup: backup,
          expectedProfileId: profile,
          password: password,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects unsupported KDF work factor before deriving', () async {
      final backup = await service.seal(
        profileId: profile,
        password: password,
        payload: payload,
      );
      backup[8] = backup[8] ^ 0x01;

      await expectLater(
        service.open(
          backup: backup,
          expectedProfileId: profile,
          password: password,
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects passwords shorter than twelve characters', () async {
      await expectLater(
        service.seal(
            profileId: profile, password: 'short-pass', payload: payload),
        throwsArgumentError,
      );
    });
  });
}
