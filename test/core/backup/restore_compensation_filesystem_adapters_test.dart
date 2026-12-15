import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_filesystem_adapters.dart';
import 'package:my_money_manager/core/backup/restore_compensation_fresh_reauthentication_gate.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_authenticator.dart';
import 'package:my_money_manager/core/backup/restore_compensation_generation_decision_planner.dart';
import 'package:my_money_manager/core/backup/restore_compensation_transaction_protocol.dart';
import 'package:my_money_manager/core/profiles/profile_id.dart';

void main() {
  const profile = ProfileId('profile-1');
  const digest =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

  CompensationGenerationAuthentication report() =>
      const CompensationGenerationAuthentication(
        kind: CompensationGenerationKind.liveGeneration,
        status: CompensationGenerationStatus.authenticated,
        profileId: profile,
        markerDigest: digest,
        databasePath: '/live.db',
        receiptDirectoryPath: '/receipts',
        attachmentCount: 0,
        authenticatedReceiptCount: 0,
        tableCounts: {},
        summary: 'authenticated',
      );

  FreshRecoveryAuthorization authorization() => FreshRecoveryAuthorization(
        status: FreshRecoveryAuthorizationStatus.authorizedForReviewOnly,
        profileId: profile,
        markerPath: '/staging/marker.json',
        markerDigest: digest,
        choice: CompensationRecoveryGenerationChoice.liveGeneration,
        selectedGeneration: report(),
        summary: 'fresh',
      );

  Future<CompensationTransactionJournal> initialJournal() async {
    final journal =
        RestoreCompensationTransactionProtocol().prepare(authorization());
    return journal;
  }

  test('file journal store creates exclusively and appends ordered snapshots',
      () async {
    final temp = await Directory.systemTemp.createTemp('mmm-journal-store-');
    addTearDown(() => temp.delete(recursive: true));
    final store = FileCompensationTransactionJournalStore(
      journalDirectory: temp,
      transactionFileName: 'profile-1.txn.jsonl',
    );
    final initial = await initialJournal();
    await store.createExclusive(initial);
    await expectLater(store.createExclusive(initial), throwsStateError);

    final intent =
        initial.begin(CompensationTransactionOperation.preserveLiveDatabase);
    await store.saveDurably(intent);
    final completed = intent.completeInFlight();
    await store.saveDurably(completed);

    final snapshots = await store.readSnapshots();
    expect(snapshots, hasLength(3));
    expect(snapshots.last.phase,
        CompensationTransactionPhase.liveDatabasePreserved);
  });

  test('partial journal tail is preserved and rejected', () async {
    final temp = await Directory.systemTemp.createTemp('mmm-journal-tail-');
    addTearDown(() => temp.delete(recursive: true));
    final store = FileCompensationTransactionJournalStore(
      journalDirectory: temp,
      transactionFileName: 'profile-1.txn.jsonl',
    );
    await store.createExclusive(await initialJournal());
    await File('${temp.path}/profile-1.txn.jsonl')
        .writeAsString('{"partial"', mode: FileMode.append);
    await expectLater(store.readSnapshots(), throwsFormatException);
  });

  test('journal rejects symlink path as journal file', () async {
    final temp = await Directory.systemTemp.createTemp('mmm-journal-link-');
    addTearDown(() => temp.delete(recursive: true));
    final target = File('${temp.path}/target');
    await target.writeAsString('target');
    await Link('${temp.path}/profile-1.txn.jsonl').create(target.path);
    final store = FileCompensationTransactionJournalStore(
      journalDirectory: temp,
      transactionFileName: 'profile-1.txn.jsonl',
    );
    await expectLater(
        store.readSnapshots(), throwsA(isA<FileSystemException>()));
  });

  test('verified staging copies and hashes file without promoting it',
      () async {
    final temp = await Directory.systemTemp.createTemp('mmm-file-stage-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    final payload = List<int>.generate(4096, (index) => index % 251);
    await source.writeAsBytes(payload);
    final hash = await Sha256().hash(payload);
    final expected =
        hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

    final staged = await VerifiedFileStagingAdapter().stage(
      source: source,
      destinationDirectory: temp,
      stagingFileName: 'candidate.stage',
      expectedSha256: expected,
      expectedLength: payload.length,
    );

    expect(staged.length, payload.length);
    expect(staged.sha256, expected);
    expect(staged.path, File(staged.path).absolute.path);
    expect(staged.path, p.normalize(staged.path));
    expect(staged.path, endsWith('candidate.stage'));
    expect(await File(staged.path).readAsBytes(), payload);
    expect(await File('${temp.path}/canonical.db').exists(), isFalse);
  });

  test(
      'staging preserves copied evidence on digest failure and creates no stage on length failure',
      () async {
    final temp =
        await Directory.systemTemp.createTemp('mmm-file-stage-evidence-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    const payload = 'authentic bytes';
    await source.writeAsString(payload);
    final adapter = VerifiedFileStagingAdapter();

    // A length mismatch is detected on the opened source before an output
    // staging file is created.
    await expectLater(
      adapter.stage(
        source: source,
        destinationDirectory: temp,
        stagingFileName: 'length-mismatch.stage',
        expectedSha256: digest,
        expectedLength: payload.length + 1,
      ),
      throwsStateError,
    );
    expect(
      await File('${temp.path}/length-mismatch.stage').exists(),
      isFalse,
    );

    // A digest mismatch occurs after the bytes have been copied. The
    // deliberately retained staging file is evidence and is not promoted.
    await expectLater(
      adapter.stage(
        source: source,
        destinationDirectory: temp,
        stagingFileName: 'digest-mismatch.stage',
        expectedSha256: digest,
        expectedLength: payload.length,
      ),
      throwsStateError,
    );
    final evidence = File('${temp.path}/digest-mismatch.stage');
    expect(await evidence.exists(), isTrue);
    expect(await evidence.readAsString(), payload);
    expect(await File('${temp.path}/canonical.db').exists(), isFalse);
  });

  test('staging rejects invalid metadata before creating any artifact',
      () async {
    final temp =
        await Directory.systemTemp.createTemp('mmm-file-stage-invalid-input-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    await source.writeAsString('valid source');
    final adapter = VerifiedFileStagingAdapter();

    final invalidCases = <({String name, String sha, int length})>[
      (name: '../escape.stage', sha: digest, length: 12),
      (name: 'candidate.stage', sha: 'A' * 64, length: 12),
      (name: 'candidate.stage', sha: 'abc', length: 12),
      (name: 'candidate.stage', sha: digest, length: -1),
    ];

    for (var index = 0; index < invalidCases.length; index++) {
      final item = invalidCases[index];
      await expectLater(
        adapter.stage(
          source: source,
          destinationDirectory: temp,
          stagingFileName: item.name,
          expectedSha256: item.sha,
          expectedLength: item.length,
        ),
        throwsArgumentError,
      );
    }

    expect(
      temp
          .listSync()
          .where((entity) => entity.path.endsWith('.stage'))
          .toList(),
      isEmpty,
    );
    expect(await source.readAsString(), 'valid source');
  });

  test('staging rejects a directory source before creating a staged file',
      () async {
    final temp = await Directory.systemTemp
        .createTemp('mmm-file-stage-directory-source-');
    addTearDown(() => temp.delete(recursive: true));
    final sourceDirectory = Directory('${temp.path}/source-directory');
    await sourceDirectory.create();

    await expectLater(
      VerifiedFileStagingAdapter().stage(
        source: File(sourceDirectory.path),
        destinationDirectory: temp,
        stagingFileName: 'directory-source.stage',
        expectedSha256: digest,
        expectedLength: 0,
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(
      await File('${temp.path}/directory-source.stage').exists(),
      isFalse,
    );
  });

  test('staging rejects a symlink or missing destination directory', () async {
    final temp = await Directory.systemTemp
        .createTemp('mmm-file-stage-destination-directory-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    const payload = 'source';
    await source.writeAsString(payload);
    final hash = await Sha256().hash(payload.codeUnits);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final adapter = VerifiedFileStagingAdapter();

    final realDirectory = Directory('${temp.path}/real-destination');
    await realDirectory.create();
    final directoryLink = Link('${temp.path}/destination-link');
    await directoryLink.create(realDirectory.path);

    await expectLater(
      adapter.stage(
        source: source,
        destinationDirectory: Directory(directoryLink.path),
        stagingFileName: 'symlink-directory.stage',
        expectedSha256: expected,
        expectedLength: payload.length,
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(
      await File('${realDirectory.path}/symlink-directory.stage').exists(),
      isFalse,
    );

    final missingDirectory = Directory('${temp.path}/missing-destination');
    await expectLater(
      adapter.stage(
        source: source,
        destinationDirectory: missingDirectory,
        stagingFileName: 'missing-directory.stage',
        expectedSha256: expected,
        expectedLength: payload.length,
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await missingDirectory.exists(), isFalse);
  });

  test('staging rejects a symlink source without creating a staged file',
      () async {
    final temp =
        await Directory.systemTemp.createTemp('mmm-file-stage-source-link-');
    addTearDown(() => temp.delete(recursive: true));
    final target = File('${temp.path}/target.db');
    await target.writeAsString('trusted target');
    final sourceLink = Link('${temp.path}/source-link.db');
    await sourceLink.create(target.path);
    final hash = await Sha256().hash('trusted target'.codeUnits);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

    await expectLater(
      VerifiedFileStagingAdapter().stage(
        source: File(sourceLink.path),
        destinationDirectory: temp,
        stagingFileName: 'source-link.stage',
        expectedSha256: expected,
        expectedLength: 'trusted target'.length,
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await File('${temp.path}/source-link.stage').exists(), isFalse);
    expect(await target.readAsString(), 'trusted target');
  });

  test(
      'staging rejects directory and symlink destination collisions without altering targets',
      () async {
    final temp = await Directory.systemTemp
        .createTemp('mmm-file-stage-destination-types-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    const payload = 'source bytes';
    await source.writeAsString(payload);
    final hash = await Sha256().hash(payload.codeUnits);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final adapter = VerifiedFileStagingAdapter();

    final directoryCollision = Directory('${temp.path}/directory.stage');
    await directoryCollision.create();
    final directorySentinel = File('${directoryCollision.path}/keep.txt');
    await directorySentinel.writeAsString('keep directory');
    await expectLater(
      adapter.stage(
        source: source,
        destinationDirectory: temp,
        stagingFileName: 'directory.stage',
        expectedSha256: expected,
        expectedLength: payload.length,
      ),
      throwsStateError,
    );
    expect(await directorySentinel.readAsString(), 'keep directory');

    final linkTarget = File('${temp.path}/link-target');
    await linkTarget.writeAsString('keep target');
    final destinationLink = Link('${temp.path}/linked.stage');
    await destinationLink.create(linkTarget.path);
    await expectLater(
      adapter.stage(
        source: source,
        destinationDirectory: temp,
        stagingFileName: 'linked.stage',
        expectedSha256: expected,
        expectedLength: payload.length,
      ),
      throwsStateError,
    );
    expect(await linkTarget.readAsString(), 'keep target');
    expect(await destinationLink.target(), linkTarget.path);
  });

  test(
      'verified staging rejects source digest mismatch and destination collision',
      () async {
    final temp =
        await Directory.systemTemp.createTemp('mmm-file-stage-reject-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    await source.writeAsString('authentic');
    final adapter = VerifiedFileStagingAdapter();
    await expectLater(
      adapter.stage(
        source: source,
        destinationDirectory: temp,
        stagingFileName: 'bad.stage',
        expectedSha256: digest,
        expectedLength: 9,
      ),
      throwsStateError,
    );
    final collision = File('${temp.path}/exists.stage');
    await collision.writeAsString('keep');
    await expectLater(
      adapter.stage(
        source: source,
        destinationDirectory: temp,
        stagingFileName: 'exists.stage',
        expectedSha256: digest,
        expectedLength: 9,
      ),
      throwsStateError,
    );
    expect(await collision.readAsString(), 'keep');
  });

  test('bounded verified read returns immutable bytes and enforces its limit',
      () async {
    final temp =
        await Directory.systemTemp.createTemp('mmm-file-stage-snapshot-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    const payload = 'verified immutable snapshot';
    await source.writeAsString(payload);
    final hash = await Sha256().hash(payload.codeUnits);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final adapter = VerifiedFileStagingAdapter();
    final staged = await adapter.stage(
      source: source,
      destinationDirectory: temp,
      stagingFileName: 'snapshot.stage',
      expectedSha256: expected,
      expectedLength: payload.length,
    );

    final snapshot = await adapter.readVerifiedBytes(
      staged,
      maximumBytes: payload.length,
    );
    expect(snapshot, payload.codeUnits);
    expect(() => snapshot[0] = 0, throwsUnsupportedError);
    await expectLater(
      adapter.readVerifiedBytes(staged, maximumBytes: payload.length - 1),
      throwsArgumentError,
    );
    await expectLater(
      adapter.readVerifiedBytes(staged, maximumBytes: -1),
      throwsArgumentError,
    );
    await expectLater(
      adapter.readVerifiedBytes(
        staged,
        maximumBytes:
            VerifiedFileStagingAdapter.maximumInMemorySnapshotBytes + 1,
      ),
      throwsArgumentError,
    );

    await File(staged.path).writeAsString('changed snapshot');
    expect(snapshot, payload.codeUnits);
    await expectLater(
      adapter.readVerifiedBytes(staged, maximumBytes: payload.length),
      throwsStateError,
    );
  });

  test('verified staging receipt detects later modification', () async {
    final temp =
        await Directory.systemTemp.createTemp('mmm-file-stage-recheck-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    const payload = 'verified payload';
    await source.writeAsString(payload);
    final hash = await Sha256().hash(payload.codeUnits);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final adapter = VerifiedFileStagingAdapter();
    final staged = await adapter.stage(
      source: source,
      destinationDirectory: temp,
      stagingFileName: 'candidate.stage',
      expectedSha256: expected,
      expectedLength: payload.length,
    );

    final verifiedHandle = await adapter.openVerified(staged);
    try {
      expect(await verifiedHandle.read(staged.length), payload.codeUnits);
    } finally {
      await verifiedHandle.close();
    }
    await adapter.verify(staged);
    await File(staged.path).writeAsString('modified payload');
    await expectLater(adapter.verify(staged), throwsStateError);
  });

  test('verified staging receipt rejects a replaced symlink path', () async {
    final temp = await Directory.systemTemp.createTemp('mmm-file-stage-link-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    await source.writeAsString('safe');
    final hash = await Sha256().hash('safe'.codeUnits);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final adapter = VerifiedFileStagingAdapter();
    final staged = await adapter.stage(
      source: source,
      destinationDirectory: temp,
      stagingFileName: 'candidate.stage',
      expectedSha256: expected,
      expectedLength: 4,
    );
    await File(staged.path).delete();
    final target = File('${temp.path}/target');
    await target.writeAsString('safe');
    await Link(staged.path).create(target.path);

    await expectLater(
        adapter.verify(staged), throwsA(isA<FileSystemException>()));
  });

  test('verified staging supports an empty source with its exact SHA-256',
      () async {
    final temp = await Directory.systemTemp.createTemp('mmm-file-stage-empty-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/empty.db');
    await source.writeAsBytes(const <int>[]);
    final hash = await Sha256().hash(const <int>[]);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

    final staged = await VerifiedFileStagingAdapter().stage(
      source: source,
      destinationDirectory: temp,
      stagingFileName: 'empty.stage',
      expectedSha256: expected,
      expectedLength: 0,
    );

    expect(staged.length, 0);
    expect(staged.sha256, expected);
    expect(await File(staged.path).length(), 0);
  });

  test('bounded verified read accepts an empty snapshot at a zero-byte limit',
      () async {
    final temp =
        await Directory.systemTemp.createTemp('mmm-file-stage-empty-snapshot-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/empty.db');
    await source.writeAsBytes(const <int>[]);
    final hash = await Sha256().hash(const <int>[]);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final adapter = VerifiedFileStagingAdapter();
    final staged = await adapter.stage(
      source: source,
      destinationDirectory: temp,
      stagingFileName: 'empty-snapshot.stage',
      expectedSha256: expected,
      expectedLength: 0,
    );

    final snapshot = await adapter.readVerifiedBytes(
      staged,
      maximumBytes: 0,
    );
    expect(snapshot, isEmpty);
    expect(snapshot, isA<List<int>>());
    expect(() => snapshot.add(1), throwsUnsupportedError);

    final handle = await adapter.openVerified(staged);
    try {
      expect(await handle.read(1), isEmpty);
    } finally {
      await handle.close();
    }
  });

  test('verified readers reject same-length staged content tampering',
      () async {
    final temp = await Directory.systemTemp
        .createTemp('mmm-file-stage-same-length-tamper-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    const original = 'original';
    const tampered = 'tamper!!';
    expect(tampered.length, original.length);
    await source.writeAsString(original);
    final hash = await Sha256().hash(original.codeUnits);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final adapter = VerifiedFileStagingAdapter();
    final staged = await adapter.stage(
      source: source,
      destinationDirectory: temp,
      stagingFileName: 'same-length-tamper.stage',
      expectedSha256: expected,
      expectedLength: original.length,
    );

    await File(staged.path).writeAsString(tampered);
    expect(await File(staged.path).length(), original.length);

    await expectLater(adapter.verify(staged), throwsStateError);
    await expectLater(
      adapter.readVerifiedBytes(staged, maximumBytes: original.length),
      throwsStateError,
    );
  });

  test('verified readers reject staged files that exceed the receipt length',
      () async {
    final temp =
        await Directory.systemTemp.createTemp('mmm-file-stage-length-overrun-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    const payload = 'safe';
    await source.writeAsString(payload);
    final hash = await Sha256().hash(payload.codeUnits);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final adapter = VerifiedFileStagingAdapter();
    final staged = await adapter.stage(
      source: source,
      destinationDirectory: temp,
      stagingFileName: 'length-overrun.stage',
      expectedSha256: expected,
      expectedLength: payload.length,
    );

    final stagedFile = File(staged.path);
    await stagedFile.writeAsString('$payload-extra');
    final observedBytes = await stagedFile.readAsBytes();
    expect(observedBytes.length, greaterThan(staged.length));

    await expectLater(adapter.verify(staged), throwsStateError);
    await expectLater(
      adapter.readVerifiedBytes(
        staged,
        maximumBytes: VerifiedFileStagingAdapter.maximumInMemorySnapshotBytes,
      ),
      throwsStateError,
    );
    expect(await stagedFile.readAsBytes(), observedBytes);
  });

  test('verified readers reject staged files truncated below receipt length',
      () async {
    final temp = await Directory.systemTemp
        .createTemp('mmm-file-stage-length-truncation-');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/source.db');
    const payload = 'complete-payload';
    await source.writeAsString(payload);
    final hash = await Sha256().hash(payload.codeUnits);
    final expected =
        hash.bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final adapter = VerifiedFileStagingAdapter();
    final staged = await adapter.stage(
      source: source,
      destinationDirectory: temp,
      stagingFileName: 'truncated.stage',
      expectedSha256: expected,
      expectedLength: payload.length,
    );

    final stagedFile = File(staged.path);
    final truncatedBytes = payload.codeUnits.sublist(0, payload.length - 3);
    await stagedFile.writeAsBytes(truncatedBytes);
    expect(await stagedFile.length(), lessThan(staged.length));

    await expectLater(adapter.verify(staged), throwsStateError);
    await expectLater(
      adapter.readVerifiedBytes(
        staged,
        maximumBytes: VerifiedFileStagingAdapter.maximumInMemorySnapshotBytes,
      ),
      throwsStateError,
    );
    expect(await stagedFile.readAsBytes(), truncatedBytes);
  });

  test('journal rejects a symlink lock file without changing its target',
      () async {
    final temp =
        await Directory.systemTemp.createTemp('mmm-journal-lock-link-');
    addTearDown(() => temp.delete(recursive: true));
    final target = File('${temp.path}/lock-target');
    const sentinel = 'preserve-lock-target';
    await target.writeAsString(sentinel);
    final lockLink = Link('${temp.path}/profile-1.txn.jsonl.lock');
    await lockLink.create(target.path);

    final store = FileCompensationTransactionJournalStore(
      journalDirectory: temp,
      transactionFileName: 'profile-1.txn.jsonl',
    );
    await expectLater(
      store.readSnapshots(),
      throwsA(isA<FileSystemException>()),
    );

    expect(await target.readAsString(), sentinel);
    expect(await lockLink.target(), target.path);
    expect(
      await File('${temp.path}/profile-1.txn.jsonl').exists(),
      isFalse,
    );
  });

  test('file journal creation rejects a non-initial first snapshot', () async {
    final temp = await Directory.systemTemp.createTemp('mmm-journal-init-');
    addTearDown(() => temp.delete(recursive: true));
    final store = FileCompensationTransactionJournalStore(
      journalDirectory: temp,
      transactionFileName: 'profile-1.txn.jsonl',
    );
    final initial = await initialJournal();
    final invalid = CompensationTransactionJournal.decode(
      initial.begin(CompensationTransactionOperation.preserveLiveDatabase).encode(),
    );
    await expectLater(store.createExclusive(invalid), throwsStateError);
    expect(await File(p.join(temp.path, 'profile-1.txn.jsonl')).exists(), isFalse);
  });

  test('file journal rejects duplicate and skipped durable transitions', () async {
    final temp = await Directory.systemTemp.createTemp('mmm-journal-order-');
    addTearDown(() => temp.delete(recursive: true));
    final store = FileCompensationTransactionJournalStore(
      journalDirectory: temp,
      transactionFileName: 'profile-1.txn.jsonl',
    );
    final initial = await initialJournal();
    await store.createExclusive(initial);
    final intent = initial.begin(CompensationTransactionOperation.preserveLiveDatabase);
    final completed = intent.completeInFlight();
    await expectLater(store.saveDurably(completed), throwsStateError);
    expect(await store.readSnapshots(), hasLength(1));
    await store.saveDurably(intent);
    await expectLater(store.saveDurably(intent), throwsStateError);
    await store.saveDurably(completed);
    final snapshots = await store.readSnapshots();
    expect(snapshots, hasLength(3));
    expect(snapshots[1].isValidSuccessor(snapshots[2]), isTrue);
  });

  test('file journal reader rejects a truncated initial prefix', () async {
    final temp = await Directory.systemTemp.createTemp('mmm-journal-prefix-');
    addTearDown(() => temp.delete(recursive: true));
    final store = FileCompensationTransactionJournalStore(
      journalDirectory: temp,
      transactionFileName: 'profile-1.txn.jsonl',
    );
    final initial = await initialJournal();
    final intent = initial.begin(CompensationTransactionOperation.preserveLiveDatabase);
    final completed = intent.completeInFlight();
    await File(p.join(temp.path, 'profile-1.txn.jsonl')).writeAsString(completed.encode() + '\n');
    await expectLater(store.readSnapshots(), throwsFormatException);
  });
}
