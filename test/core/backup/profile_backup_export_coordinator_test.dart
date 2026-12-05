import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/backup_payload_archive.dart';
import 'package:my_money_manager/core/backup/password_protected_backup_service.dart';
import 'package:my_money_manager/core/backup/profile_backup_export_coordinator.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';
import 'package:my_money_manager/core/security/profile_key_envelope_service.dart';

class _MemoryEnvelopeStore implements ProfileKeyEnvelopeStore {
  _MemoryEnvelopeStore(this.value);
  final String? value;

  @override
  Future<bool> contains(ProfileId profileId) async => value != null;
  @override
  Future<void> delete(ProfileId profileId) async {}
  @override
  Future<String?> read(ProfileId profileId) async => value;
  @override
  Future<void> write(ProfileId profileId, String envelope) async {
    throw UnimplementedError();
  }
}

void main() {
  late Directory temp;
  late Directory documents;
  late Directory temporaryRoot;
  late ProfileBackupExportCoordinator coordinator;
  final profile = ProfileId('profile-export-coordinator');
  const password = 'profile backup password 2026';
  const masterPassword = 'verified master password 2026';

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('mmm-profile-export-test-');
    documents = Directory('${temp.path}/documents');
    temporaryRoot = Directory('${temp.path}/temporary');
    await documents.create();
    await temporaryRoot.create();

    final receiptRoot = Directory(
      '${documents.path}/private_receipts/${profile.value}/transaction-1',
    );
    await receiptRoot.create(recursive: true);
    await File('${receiptRoot.path}/receipt-a.enc')
        .writeAsBytes([1, 2, 3, 4, 5]);
    await File('${receiptRoot.path}/receipt-b.enc').writeAsBytes([9, 8, 7, 6]);

    coordinator = ProfileBackupExportCoordinator(
      exportClosedDatabase: ({
        required ProfileId profileId,
        required String destinationPath,
      }) async {
        expect(profileId, profile);
        await File(destinationPath).writeAsBytes([21, 22, 23, 24]);
      },
      databaseKeyEnvelopeStore: _MemoryEnvelopeStore('database-envelope-v1'),
      listReferencedReceiptPaths: ({
        required ProfileId profileId,
      }) async =>
          [
        'private_receipts/${profile.value}/transaction-1/receipt-a.enc',
        'private_receipts/${profile.value}/transaction-1/receipt-b.enc',
      ],
      exportPortableReceiptKeyEnvelope: ({
        required ProfileId profileId,
        required String verifiedMasterPassword,
      }) async {
        expect(profileId, profile);
        expect(verifiedMasterPassword, masterPassword);
        return 'portable-receipt-envelope-v1';
      },
      exportRegistryRecoveryEnvelope: () async => [31, 32, 33, 34],
      exportProfileRegistrySnapshot: ({required ProfileId profileId}) async {
        expect(profileId, profile);
        return [41, 42, 43, 44];
      },
    );
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('collects database, receipt files, key envelopes and recovery envelope',
      () async {
    final backup = await coordinator.createBackup(
      profileId: profile,
      password: password,
      verifiedMasterPassword: masterPassword,
      documentsDirectory: documents,
      temporaryRoot: temporaryRoot,
    );

    final authenticated = await PasswordProtectedBackupService().open(
      backup: backup,
      expectedProfileId: profile,
      password: password,
    );
    final entries = BackupPayloadArchive().decode(authenticated);

    expect(entries.keys.toSet(), {
      'profile_manifest.json',
      'profile.db',
      'keys/database-key.envelope',
      'keys/receipt-key.portable-envelope',
      'recovery/registry-recovery.envelope',
      'registry/profile.snapshot',
      'private_receipts/${profile.value}/transaction-1/receipt-a.enc',
      'private_receipts/${profile.value}/transaction-1/receipt-b.enc',
    });
    expect(entries['profile.db'], [21, 22, 23, 24]);
    expect(
      utf8.decode(entries['keys/database-key.envelope']!),
      'database-envelope-v1',
    );
    expect(
      utf8.decode(entries['keys/receipt-key.portable-envelope']!),
      'portable-receipt-envelope-v1',
    );
    expect(entries['recovery/registry-recovery.envelope'], [31, 32, 33, 34]);
    expect(entries['registry/profile.snapshot'], [41, 42, 43, 44]);
    expect(
      entries['private_receipts/${profile.value}/transaction-1/receipt-a.enc'],
      [1, 2, 3, 4, 5],
    );
    final manifest = jsonDecode(utf8.decode(entries['profile_manifest.json']!));
    expect(manifest['profile_id'], profile.value);
    expect(manifest['database_entry'], 'profile.db');
  });

  test('rejects missing database key envelope', () async {
    final invalidCoordinator = ProfileBackupExportCoordinator(
      exportClosedDatabase: ({
        required ProfileId profileId,
        required String destinationPath,
      }) async {
        fail('Database export must not start without its key envelope.');
      },
      databaseKeyEnvelopeStore: _MemoryEnvelopeStore(null),
      listReferencedReceiptPaths: ({
        required ProfileId profileId,
      }) async =>
          [],
      exportPortableReceiptKeyEnvelope: ({
        required ProfileId profileId,
        required String verifiedMasterPassword,
      }) async =>
          'receipt-envelope',
      exportRegistryRecoveryEnvelope: () async => [1, 2, 3],
      exportProfileRegistrySnapshot: ({required ProfileId profileId}) async =>
          [4, 5, 6],
    );

    await expectLater(
      invalidCoordinator.createBackup(
        profileId: profile,
        password: password,
        verifiedMasterPassword: masterPassword,
        documentsDirectory: documents,
        temporaryRoot: temporaryRoot,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('rejects a missing profile registry snapshot', () async {
    final invalidCoordinator = ProfileBackupExportCoordinator(
      exportClosedDatabase: ({
        required ProfileId profileId,
        required String destinationPath,
      }) async {
        await File(destinationPath).writeAsBytes([21, 22, 23, 24]);
      },
      databaseKeyEnvelopeStore: _MemoryEnvelopeStore('database-envelope-v1'),
      listReferencedReceiptPaths: ({required ProfileId profileId}) async => [],
      exportPortableReceiptKeyEnvelope: ({
        required ProfileId profileId,
        required String verifiedMasterPassword,
      }) async =>
          'receipt-envelope',
      exportRegistryRecoveryEnvelope: () async => [1, 2, 3],
      exportProfileRegistrySnapshot: ({required ProfileId profileId}) async =>
          [],
    );

    await expectLater(
      invalidCoordinator.createBackup(
        profileId: profile,
        password: password,
        verifiedMasterPassword: masterPassword,
        documentsDirectory: documents,
        temporaryRoot: temporaryRoot,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('rejects empty receipt files rather than silently omitting them',
      () async {
    final empty = File(
      '${documents.path}/private_receipts/${profile.value}/transaction-1/empty.enc',
    );
    await empty.create();
    await expectLater(
      coordinator.createBackup(
        profileId: profile,
        password: password,
        verifiedMasterPassword: masterPassword,
        documentsDirectory: documents,
        temporaryRoot: temporaryRoot,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('rejects a database-referenced receipt that was not collected',
      () async {
    final missingReferenceCoordinator = ProfileBackupExportCoordinator(
      exportClosedDatabase: ({
        required ProfileId profileId,
        required String destinationPath,
      }) async {
        await File(destinationPath).writeAsBytes([21, 22, 23, 24]);
      },
      databaseKeyEnvelopeStore: _MemoryEnvelopeStore('database-envelope-v1'),
      listReferencedReceiptPaths: ({
        required ProfileId profileId,
      }) async =>
          [
        'private_receipts/${profile.value}/transaction-missing/absent.enc',
      ],
      exportPortableReceiptKeyEnvelope: ({
        required ProfileId profileId,
        required String verifiedMasterPassword,
      }) async =>
          'portable-receipt-envelope-v1',
      exportRegistryRecoveryEnvelope: () async => [31, 32, 33, 34],
      exportProfileRegistrySnapshot: ({required ProfileId profileId}) async {
        expect(profileId, profile);
        return [41, 42, 43, 44];
      },
    );

    await expectLater(
      missingReferenceCoordinator.createBackup(
        profileId: profile,
        password: password,
        verifiedMasterPassword: masterPassword,
        documentsDirectory: documents,
        temporaryRoot: temporaryRoot,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('removes temporary export workspace after success', () async {
    await coordinator.createBackup(
      profileId: profile,
      password: password,
      verifiedMasterPassword: masterPassword,
      documentsDirectory: documents,
      temporaryRoot: temporaryRoot,
    );

    expect(
      await temporaryRoot.list(followLinks: false).toList(),
      isEmpty,
    );
  });
}
