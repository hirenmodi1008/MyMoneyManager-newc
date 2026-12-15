import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';

class MemoryCredentialStore implements MasterCredentialStore {
  String? record;
  @override
  Future<void> deleteRecord() async => record = null;
  @override
  Future<String?> readRecord() async => record;
  @override
  Future<void> writeRecord(String value) async => record = value;
}

void main() {
  group('MasterCredentialService', () {
    late MemoryCredentialStore store;
    late MasterCredentialService service;

    setUp(() {
      store = MemoryCredentialStore();
      service = MasterCredentialService(
        store: store,
        derivation: Pbkdf2(
          macAlgorithm: Hmac.sha256(),
          iterations: 1000,
          bits: 256,
        ),
      );
    });

    test('stores verifier and verifies correct password only', () async {
      await service.setMasterPassword('A-long-passphrase-2026');
      expect(await service.isConfigured, isTrue);
      expect(await service.verify('A-long-passphrase-2026'), isTrue);
      expect(await service.verify('wrong-passphrase'), isFalse);
      expect(store.record, isNot(contains('A-long-passphrase-2026')));
    });

    test('rejects passwords shorter than eight characters', () async {
      await expectLater(
        service.setMasterPassword('Abc1234'),
        throwsArgumentError,
      );
      expect(await service.isConfigured, isFalse);
    });

    test('accepts exactly eight characters and verifies them', () async {
      await service.setMasterPassword('Abcd1234');
      expect(await service.isConfigured, isTrue);
      expect(await service.verify('Abcd1234'), isTrue);
      expect(await service.verify('Abcd123'), isFalse);
    });

    test('does not overwrite an existing credential', () async {
      await service.setMasterPassword('A-long-passphrase-2026');
      await expectLater(
        service.setMasterPassword('Another-long-passphrase'),
        throwsStateError,
      );
      expect(await service.verify('A-long-passphrase-2026'), isTrue);
    });

    test('rejects decoded salt and verifier with invalid lengths', () async {
      final malformed = <String, Object>{
        'v': 1,
        'kdf': 'pbkdf2-hmac-sha256',
        'iterations': 310000,
        'salt': 'AA==',
        'verifier': 'AA==',
      };
      store.record = base64UrlEncode(utf8.encode(jsonEncode(malformed)));

      expect(await service.verify('any-password'), isFalse);
    });

    test('clears verifier state after failed password verification', () async {
      await service.setMasterPassword('A-long-passphrase-2026');

      expect(await service.verify('incorrect-password'), isFalse);
      expect(await service.verify('A-long-passphrase-2026'), isTrue);
    });

    test('malformed verifier fails closed', () async {
      store.record = 'not-a-valid-record';
      expect(await service.verify('anything-long-enough'), isFalse);
    });
  });
}
