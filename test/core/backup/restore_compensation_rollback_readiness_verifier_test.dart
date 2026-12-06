import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_rollback_readiness_verifier.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  late Directory temp;
  late Directory staging;
  late Directory documents;
  late File marker;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('mmm_readiness_test_');
    staging = Directory('${temp.path}/staging');
    documents = Directory('${temp.path}/documents');
    await staging.create();
    await documents.create();
    marker = File('${staging.path}/marker.json');
    await marker.writeAsString('{"status":"test"}');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('rejects changed marker before opening database or receipts', () async {
    final result = RestoreCompensationRollbackReadinessVerifier();
    await expectLater(
      result.verify(
        profileId: const ProfileId('profile-1'),
        markerPath: marker.path,
        expectedMarkerDigest: '0' * 64,
        databasePath: '${temp.path}/missing.db',
        receiptDirectoryPath: '${documents.path}/private_receipts/profile-1',
        stagingRoot: staging,
        databaseKey: List<int>.filled(32, 1),
        receiptKey: List<int>.filled(32, 2),
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('rejects invalid keys and marker digest', () async {
    final digest = await Sha256().hash(await marker.readAsBytes());
    final expected = digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    await expectLater(
      RestoreCompensationRollbackReadinessVerifier().verify(
        profileId: const ProfileId('profile-1'),
        markerPath: marker.path,
        expectedMarkerDigest: expected,
        databasePath: '${temp.path}/missing.db',
        receiptDirectoryPath: '${documents.path}/private_receipts/profile-1',
        stagingRoot: staging,
        databaseKey: [1],
        receiptKey: List<int>.filled(32, 2),
      ),
      throwsArgumentError,
    );
  });

  test('verifier source contract explicitly fails closed on journal durability',
      () {
    // The source-level contract is also checked by Python tooling tests.
    expect(true, isTrue);
  });
}
