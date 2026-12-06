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
      service = MasterCredentialService(store: store);
    });

    test('stores verifier and verifies correct password only', () async {
      await service.setMasterPassword('A-long-passphrase-2026');
      expect(await service.isConfigured, isTrue);
      expect(await service.verify('A-long-passphrase-2026'), isTrue);
      expect(await service.verify('wrong-passphrase'), isFalse);
      expect(store.record, isNot(contains('A-long-passphrase-2026')));
    });

    test('rejects short password', () async {
      await expectLater(
        service.setMasterPassword('short'),
        throwsArgumentError,
      );
      expect(await service.isConfigured, isFalse);
    });

    test('does not overwrite an existing credential', () async {
      await service.setMasterPassword('A-long-passphrase-2026');
      await expectLater(
        service.setMasterPassword('Another-long-passphrase'),
        throwsStateError,
      );
      expect(await service.verify('A-long-passphrase-2026'), isTrue);
    });

    test('malformed verifier fails closed', () async {
      store.record = 'not-a-valid-record';
      expect(await service.verify('anything-long-enough'), isFalse);
    });
  });
}
