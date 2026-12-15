import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/core/security/profile_key_envelope_service.dart';
import 'package:my_money_manager/core/security/master_password_rotation_service.dart';

class _Credentials implements MasterCredentialStore {
  String? value;
  int writeCount = 0;
  final Set<int> failBeforeCommitOnWrites = {};
  final Set<int> failAfterCommitOnWrites = {};
  @override
  Future<String?> readRecord() async => value;
  @override
  Future<void> writeRecord(String record) async {
    writeCount++;
    if (failBeforeCommitOnWrites.contains(writeCount)) {
      throw StateError('Injected credential-store write failure.');
    }
    value = record;
    if (failAfterCommitOnWrites.contains(writeCount)) {
      throw StateError('Injected failure after credential commit.');
    }
  }

  @override
  Future<void> deleteRecord() async {
    value = null;
  }
}

class _Envelopes implements ProfileKeyEnvelopeStore {
  final Map<String, String> values = {};
  int writeCount = 0;
  final Set<int> failOnWrites = {};
  @override
  Future<String?> read(ProfileId id) async => values[id.value];
  @override
  Future<void> write(ProfileId id, String value) async {
    writeCount++;
    if (failOnWrites.contains(writeCount)) {
      throw StateError('Injected profile-envelope write failure.');
    }
    values[id.value] = value;
  }

  @override
  Future<void> delete(ProfileId id) async {
    values.remove(id.value);
  }

  @override
  Future<bool> contains(ProfileId id) async => values.containsKey(id.value);
}

class _Journal implements MasterPasswordRotationJournalStore {
  String? value;
  bool failWriteBeforeCommit = false;
  bool failDeleteBeforeCommit = false;
  bool failDeleteAfterCommit = false;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String encoded) async {
    if (failWriteBeforeCommit)
      throw StateError('Injected journal write failure.');
    value = encoded;
  }

  @override
  Future<void> delete() async {
    if (failDeleteBeforeCommit)
      throw StateError('Injected journal delete failure before commit.');
    value = null;
    if (failDeleteAfterCommit)
      throw StateError('Injected journal delete failure after commit.');
  }
}

void main() {
  group('MasterPasswordRotationService', () {
    late _Credentials credentials;
    late _Envelopes envelopes;
    late _Journal journal;
    late MasterCredentialService credentialService;
    late ProfileKeyEnvelopeService envelopeService;
    late MasterPasswordRotationService rotation;
    final a = ProfileId('profile-a');
    final b = ProfileId('profile-b');
    final keyA = List<int>.generate(32, (i) => i);
    final keyB = List<int>.generate(32, (i) => 255 - i);

    setUp(() async {
      credentials = _Credentials();
      credentialService = MasterCredentialService(store: credentials);
      await credentialService.setMasterPassword('old-master-password');
      envelopes = _Envelopes();
      envelopeService = ProfileKeyEnvelopeService(
        credentialStore: credentials,
        envelopeStore: envelopes,
      );
      await envelopeService.wrapDatabaseKey(
        profileId: a,
        databaseKey: keyA,
        verifiedMasterPassword: 'old-master-password',
      );
      await envelopeService.wrapDatabaseKey(
        profileId: b,
        databaseKey: keyB,
        verifiedMasterPassword: 'old-master-password',
      );
      journal = _Journal();
      rotation = MasterPasswordRotationService(
        credentialStore: credentials,
        envelopeStore: envelopes,
        journalStore: journal,
      );
      // Fault-injection counters start at the rotation boundary, not setup.
      credentials.writeCount = 0;
      envelopes.writeCount = 0;
    });

    test('rewraps every profile key and changes the master credential',
        () async {
      await rotation.rotate(
        currentPassword: 'old-master-password',
        newPassword: 'new-master-password',
        profileIds: [a, b],
      );
      expect(await credentialService.verify('old-master-password'), isFalse);
      expect(await credentialService.verify('new-master-password'), isTrue);
      final newEnvelopeService = ProfileKeyEnvelopeService(
        credentialStore: credentials,
        envelopeStore: envelopes,
      );
      expect(
          await newEnvelopeService.unwrapDatabaseKey(
            profileId: a,
            verifiedMasterPassword: 'new-master-password',
          ),
          keyA);
      expect(
          await newEnvelopeService.unwrapDatabaseKey(
            profileId: b,
            verifiedMasterPassword: 'new-master-password',
          ),
          keyB);
      expect(journal.value, isNull);
    }, timeout: Timeout(Duration(minutes: 2)));

    test('rejects incorrect current password without changing stored data',
        () async {
      final before = Map<String, String>.from(envelopes.values);
      await expectLater(
          rotation.rotate(
            currentPassword: 'incorrect-current-password',
            newPassword: 'new-master-password',
            profileIds: [a, b],
          ),
          throwsA(isA<StateError>()));
      expect(envelopes.values, before);
      expect(await credentialService.verify('old-master-password'), isTrue);
    });

    test('rejects malformed credential salt and verifier without mutation',
        () async {
      final original = Map<String, String>.from(envelopes.values);
      for (final field in ['salt', 'verifier']) {
        final record = <String, Object>{
          'v': 1,
          'kdf': 'pbkdf2-hmac-sha256',
          'iterations': 310000,
          'salt': base64UrlEncode(List<int>.filled(32, 7)),
          'verifier': base64UrlEncode(List<int>.filled(32, 9)),
        };
        record[field] = base64UrlEncode(List<int>.filled(8, 1));
        credentials.value =
            base64UrlEncode(utf8.encode(jsonEncode(record)));
        await expectLater(
          rotation.rotate(
            currentPassword: 'old-master-password',
            newPassword: 'new-master-password',
            profileIds: [a, b],
          ),
          throwsA(isA<StateError>()),
        );
        expect(envelopes.values, original);
        expect(journal.value, isNull);
      }
    });

    test('rejects duplicate profile identifiers', () async {
      await expectLater(
          rotation.rotate(
            currentPassword: 'old-master-password',
            newPassword: 'new-master-password',
            profileIds: [a, a],
          ),
          throwsArgumentError);
    });

    test('blocks rotation while a recovery journal is pending', () async {
      journal.value = 'pending';
      await expectLater(
          rotation.rotate(
            currentPassword: 'old-master-password',
            newPassword: 'new-master-password',
            profileIds: [a, b],
          ),
          throwsA(isA<StateError>()));
    });

    test('recovers to the old password after a partial envelope write crash',
        () async {
      final oldA = envelopes.values[a.value];
      final oldB = envelopes.values[b.value];
      // First profile gets the new envelope. The second write fails, and the
      // first rollback write also fails, leaving the durable journal in place.
      envelopes.failOnWrites.addAll([2, 3]);
      await expectLater(
          rotation.rotate(
            currentPassword: 'old-master-password',
            newPassword: 'new-master-password',
            profileIds: [a, b],
          ),
          throwsA(isA<StateError>()));
      expect(journal.value, isNotNull);

      envelopes.failOnWrites.clear();
      final recovered = await rotation.recoverPendingRotation();
      expect(recovered, isTrue);
      expect(journal.value, isNull);
      expect(envelopes.values[a.value], oldA);
      expect(envelopes.values[b.value], oldB);
      expect(await credentialService.verify('old-master-password'), isTrue);
      expect(await credentialService.verify('new-master-password'), isFalse);
      expect(await rotation.recoverPendingRotation(), isFalse);
    });

    test('rolls forward when credential commit happened before the crash',
        () async {
      // Simulate a storage operation that persisted the new credential but
      // reported a failure, followed by a failed rollback credential write.
      credentials.failAfterCommitOnWrites.add(1);
      credentials.failBeforeCommitOnWrites.add(2);
      await expectLater(
          rotation.rotate(
            currentPassword: 'old-master-password',
            newPassword: 'new-master-password',
            profileIds: [a, b],
          ),
          throwsA(isA<StateError>()));
      expect(journal.value, isNotNull);
      expect(await credentialService.verify('new-master-password'), isTrue);

      credentials.failAfterCommitOnWrites.clear();
      credentials.failBeforeCommitOnWrites.clear();
      final recovered = await rotation.recoverPendingRotation();
      expect(recovered, isTrue);
      expect(journal.value, isNull);
      expect(await credentialService.verify('new-master-password'), isTrue);
      expect(await credentialService.verify('old-master-password'), isFalse);
      final afterRecovery = ProfileKeyEnvelopeService(
        credentialStore: credentials,
        envelopeStore: envelopes,
      );
      expect(
          await afterRecovery.unwrapDatabaseKey(
            profileId: a,
            verifiedMasterPassword: 'new-master-password',
          ),
          keyA);
      expect(
          await afterRecovery.unwrapDatabaseKey(
            profileId: b,
            verifiedMasterPassword: 'new-master-password',
          ),
          keyB);
      expect(await rotation.recoverPendingRotation(), isFalse);
    });

    test('does not mutate profile envelopes when journal write fails',
        () async {
      final before = Map<String, String>.from(envelopes.values);
      journal.failWriteBeforeCommit = true;
      await expectLater(
          rotation.rotate(
            currentPassword: 'old-master-password',
            newPassword: 'new-master-password',
            profileIds: [a, b],
          ),
          throwsA(isA<StateError>()));
      expect(envelopes.values, before);
      expect(await credentialService.verify('old-master-password'), isTrue);
      expect(journal.value, isNull);
    });

    test(
        'does not roll back after journal delete reports failure after deleting',
        () async {
      journal.failDeleteAfterCommit = true;
      await rotation.rotate(
        currentPassword: 'old-master-password',
        newPassword: 'new-master-password',
        profileIds: [a, b],
      );

      // The credential and every envelope are committed. A delete call that
      // reports an error after removing the journal must not trigger rollback.
      expect(journal.value, isNull);
      expect(await credentialService.verify('new-master-password'), isTrue);
      expect(await credentialService.verify('old-master-password'), isFalse);
      final currentEnvelopeService = ProfileKeyEnvelopeService(
        credentialStore: credentials,
        envelopeStore: envelopes,
      );
      expect(
          await currentEnvelopeService.unwrapDatabaseKey(
            profileId: a,
            verifiedMasterPassword: 'new-master-password',
          ),
          keyA);
      expect(
          await currentEnvelopeService.unwrapDatabaseKey(
            profileId: b,
            verifiedMasterPassword: 'new-master-password',
          ),
          keyB);
    });

    test(
        'keeps committed new-password state when journal deletion fails before commit',
        () async {
      journal.failDeleteBeforeCommit = true;
      await rotation.rotate(
        currentPassword: 'old-master-password',
        newPassword: 'new-master-password',
        profileIds: [a, b],
      );
      expect(journal.value, isNotNull);
      expect(await credentialService.verify('new-master-password'), isTrue);

      journal.failDeleteBeforeCommit = false;
      expect(await rotation.recoverPendingRotation(), isTrue);
      expect(journal.value, isNull);
      expect(await credentialService.verify('new-master-password'), isTrue);
      final currentEnvelopeService = ProfileKeyEnvelopeService(
        credentialStore: credentials,
        envelopeStore: envelopes,
      );
      expect(
          await currentEnvelopeService.unwrapDatabaseKey(
            profileId: a,
            verifiedMasterPassword: 'new-master-password',
          ),
          keyA);
      expect(
          await currentEnvelopeService.unwrapDatabaseKey(
            profileId: b,
            verifiedMasterPassword: 'new-master-password',
          ),
          keyB);
    });

    test('fails closed when journal data is corrupt', () async {
      journal.value = 'not-a-valid-rotation-journal';
      await expectLater(rotation.recoverPendingRotation(), throwsA(anything));
      expect(journal.value, isNotNull);
    });

    test('rejects an incomplete profile set before writing a rotation journal',
        () async {
      final before = Map<String, String>.from(envelopes.values);
      envelopes.values.remove(b.value);
      await expectLater(
          rotation.rotate(
            currentPassword: 'old-master-password',
            newPassword: 'new-master-password',
            profileIds: [a, b],
          ),
          throwsA(anything));
      expect(envelopes.values.containsKey(a.value), isTrue);
      expect(await credentialService.verify('old-master-password'), isTrue);
      expect(journal.value, isNull);
      expect(before.containsKey(a.value), isTrue);
    });
  });
}
